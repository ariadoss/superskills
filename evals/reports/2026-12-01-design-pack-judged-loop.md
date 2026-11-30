# Design pack against impeccable, judged loop: results (run 2026-11-29)

Protocol and thresholds: `2026-12-01-design-pack-judged-loop-PREREG.md`, written before any judge or page ran, with every amendment dated before the result it governs. Positive class for measured metrics: FAIL. The judge is a calibrated stand-in for the owner's eye (11 of 13 of the owner's sole picks), not the owner's pick.

## Tuning loop 1 (B24 to B31, F10 to F12)

Only `new` was rebuilt; `imp` and `none` pages are the 2026-11-30 ones.

- Gates on `new`: overflow 0, hidden 0, edge 0, headline 1 (limit 1), figure 1 (limit 2), font-same PASS.
- Two judges per task, a task counts only when both agree: `new` 7 (B25, B26, B30, B31, F10, F11, F12), `imp` 3 (B27, B28, B29), split 1 (B24).
- Margin 4 against a bar of 3: **loop 1 wins.** The wording was frozen as `newG` and no second loop was run.

## Confirmation `C1` (eleven fresh tasks, B32 to B39, F13 to F15)

All 33 pages built fresh on Sonnet. 22 Sonnet judges, letters shuffled with seeds 303 and 404.

Judge tally, both judges agreeing:

| Task | Judge 303 | Judge 404 | Counts |
|---|---|---|---|
| B32 pizza | `imp` | `imp` | `imp` |
| B33 dental | `new` | `new` | `new` |
| B34 nursery | `new` | `new` | `new` |
| B35 log shipper | `imp` | `imp` | `imp` |
| B36 kayaks | `imp` | `imp` | `imp` |
| B37 cinema | `new` | `imp` | none |
| B38 funeral director | `new` | `new` | `new` |
| B39 coffee | `new` | `new` | `new` |
| F13 ferry timetable | `new` | `new` | `new` |
| F14 parcel settings | `new` | `new` | `new` |
| F15 salon prices | `new` | `new` | `new` |

`new` 7, `imp` 3, split 1. Margin 4, bar 3: the judge margin is met. Every judge called its pick clear, and `none` was named worst on all 22.

Gates on `new`:

- overflow: **FAIL, 1 of 11.** F14's top navigation is a single row of tabs that runs to 526px on a 375px phone. The judges saw it too ("nav tabs overflow the header").
- edge: **FAIL, 1 of 11.** B35's install command and config sample are clipped at the phone's right edge instead of scrolling inside their box.
- headline 1 (B34, a step number at 56px over a 52px phone headline; limit 1), figure 2 (that same B34 number, and B39's 70px wordmark over a 44px headline; limit 2), hidden 0, font-same PASS (ten faces, Fraunces on two).

**Result: not a confirmed win.** The rule needs every gate to pass and the margin; the margin held, two gates did not. Under the protocol this is reported as it is.

Wraps (reported, not gated): the measuring script listed button labels on B32, B34, B36, B37, B38 and B39 as wrapped at 375px. That was a script fault, found on 2026-11-30 while building the loop-2 phone check: it counts a button as wrapped when it holds a second block, such as a hidden spinner or a day stacked over a date. Screenshots of those buttons show one-line labels. No `new` page in `C1` has a wrapped button label.

On the other arms, for context only: `imp` failed edge on B38 (sections with no side padding, which both judges named), `none` failed edge on B35.

## Tuning loop 2 (the `C1` tasks, `new` rebuilt on `newH`)

Run 2026-11-30, under the PREREG's Loop 2 section. Only `new` was rebuilt; `imp` and `none` are the `C1` pages, with the same letters as `C1`. Judge seeds 505 and 606. The protocol did not name tuning-set seeds, so these were picked before any loop-2 judge ran.

What `newH` adds to `newG`: a runnable phone check (`phone-check.html`, shipped with design-slop-check) that loads the page in a 375px frame and lists anything wider than the phone, text within 16px of either edge, clipped text, and wrapped button labels. design-states, design-hierarchy and design-direction step 8 each point at it, so fix tasks get it too.

- Gates on `new`: overflow 0, hidden 0, edge 0, headline 0 (limit 1), figure 2 (limit 2: B34's step number at 64px over a 52.5px phone headline, B39's wordmark at 62px over 46px), font-same PASS (Young Serif on two pages, nine other faces on one each). The phone check reported 0 problems on all eleven.
- Judges, both agreeing: `new` 8 (B33, B34, B37, B38, B39, F13, F14, F15), `imp` 3 (B32, B35, B36), no splits. Margin 5 against a bar of 3: **loop 2 passes every gate and the margin.** The wording was frozen as `newH` and the fresh set `C2` was built on it.
- Both `C1` gate failures are gone: F14's navigation now wraps, and B35's code boxes scroll inside themselves (`overflow-x: auto`). Two B35 judges still called its code "cut off at the right"; in a still screenshot a scrolling box looks the same as a clipped one, and the phone check found no clipped text.
- The tasks `imp` keeps are the same three as in `C1` (pizza oven, shipping container, signal flags). The tuning set has now been seen by the wording twice, so this is a tuning result, not a test.

## Measurement fault found in `C1` and loop 2: missing fonts on four `imp` pages

`imp` stores its web fonts in an `assets/` folder next to the page. The flat copies made for `C1` measuring and screenshots left that folder behind, so four `imp` pages (B35, F13, F14, F15) were captured in fallback fonts. That biases against `imp`. Those four were re-rendered with their fonts and re-judged with fresh seeds (`C1f` 303 and 404, `L2f` 505 and 606), letters unchanged.

Result: every one of the 16 re-judges named the same arm as before. B35 stays `imp`; F13, F14 and F15 stay `new`. The `C1` and loop-2 tallies and margins stand. The `C2` copies include `assets/`.

## Confirmation `C2` (eleven fresh tasks on `newH`, B40 to B47, F16 to F18)

All 33 pages built fresh on Sonnet. 22 Sonnet judges, letters shuffled with seeds 303 and 404.

| Task | Judge 303 | Judge 404 | Counts |
|---|---|---|---|
| B40 oyster farm | `imp` | `new` | none |
| B41 database migration CLI | `imp` | `imp` | `imp` |
| B42 hospice at home | `new` | `new` | `new` |
| B43 toddler music class | `new` | `new` | `new` |
| B44 bouldering gym | `new` | `new` | `new` |
| B45 bookkeeping subscription | `new` | `new` | `new` |
| B46 cocktail bar | `none` | `none` | `none` |
| B47 stonemason | `new` | `new` | `new` |
| F16 dog groomer prices | `new` | `new` | `new` |
| F17 API keys screen | `new` | `new` | `new` |
| F18 village hall events | `new` | `new` | `new` |

`new` 8, `imp` 1, `none` 1, split 1. Margin 7 against a bar of 3. `none` was named worst on 20 of 22; the other two named `new` worst, both on B46.

Gates on `new`:

- overflow 0, headline 0, figure 0, edge 0, font-same PASS (Young Serif and Schibsted Grotesk on two pages each, seven other faces on one each). The phone check reported 0 problems on all eleven.
- hidden: **FAIL, 1 of 11.** B46 (The Gilded Lily) hides 83% of its text. Sections start at `opacity: 0` behind a scroll-reveal script and appear only when scrolled into view, so the full-page capture is blank below the hero. Both judges saw it ("everything below it is empty green bands"), and that is why `none` won B46.

**Result: not a confirmed win.** The margin is the widest of the run, but the rule needs every gate, and hidden failed. This is the same fault `imp` had on B31 in the third round.

Why it got through: design-states already says "never leave a section at `opacity: 0` waiting for a scroll observer". The builder loaded that line and wrote a scroll reveal anyway, with a three-second timer that shows everything if no one scrolls. The capture is taken before the timer fires, and the gate counts what is hidden at load. The wording was present and not followed, the same as B35's code boxes in `C1`, and the phone check had no hidden-content line to catch it. Loop 3 adds that line (see the protocol).

Other arms, for context only: `imp` overflow 2 (B40 at 376px, F17 at 1010px), figure 1 (B43). `none` overflow 1 (F17), headline 1, figure 3, Fraunces on five pages, edge fails on B43 and F16.

Where `imp` won or tied: the migration CLI (a field-guide plate with the kestrel, carried down the page) and one judge's pick on the oyster farm (a shellfish harvest tag with tear-off tour stubs). Both are the same pattern as before: one loud object from the subject's own world, carried the length of the page.

## What the wording changed (newF to newG)

- design-direction step 3: after picking the idea, write one line per section saying what that section becomes in the idea's world, so the idea runs the length of the page instead of stopping at the hero.
- design-direction layout: anything that bleeds sits in a clipping wrapper.
- design-direction step 8 (new): finish on the phone; 20px side padding, no wrapped button label, nothing cut off at the right, render again after the last edit.
- design-hierarchy: a new block for information pages (the questions a visitor arrives with, data arranged by them, the current item marked, tables become labelled rows at 375px).
- design-slop-check: carry the direction down the page; a work screen stays calm but gets its own colour and mark; row 15 for phone faults; read the whole phone capture after the last edit.

## Where `imp` still wins

On the three tasks the judges gave `imp`, it built one loud world and carried it: an oven-and-fire poster for the pizza place, a shipping container for the log shipper, maritime signal flags for the kayak hire. Our pages on those tasks were cohesive but read as "a more familiar template" (B35) or "calmer in the middle sections" (B36).

## The two gate failures are one class

Both are things on a phone that are wider than the phone: a navigation row that does not wrap, a code line that is clipped rather than scrolled.

- F14 is a fix task, so it loaded design-slop-check, design-hierarchy and design-states, not design-direction's step 8. The text it had was slop-check row 15 and the hierarchy block's 375px line. Both name tables, code lines and pictures; neither names a navigation row.
- B35 is a build and had step 8, which names long code lines. The instruction was present and not followed.

The phone wording is there and was not followed on B35, and on fix tasks it does not cover navigation.

## Limits

- The judge is tuned to one reader's comments and is the same model family as the builder.
- The tuning set had been seen by the owner and by me; only `C1` is a test.
- `imp` ran outside its intended flow: no one answered its setup questions, and its runs skipped the decision page, finish reviewer and DESIGN.md.
- Fifteen `C1` builders were cut off by the Claude Code usage limit at 15:19 and resumed with "continue" after the reset: 5 `new`, 10 `imp`. Every page counted came from a builder that handed back "done".
- A parallel run of the same set on GLM-5.4 (`CZ`, started from ZCode) is not reported here; it had not finished when this was written.
- In `C2`, `imp` builders on B40, B44 and B46 ran their finish review inline instead of through a separate reviewer, B45 used a general-purpose reviewer, and B47's last fix was not re-reviewed.
- In `C2`, the judges named a cut-off navigation row on the F17 page they picked. The script measured no overflow on any `new` page; a row that scrolls sideways looks cut off in a still screenshot. Not checked by hand.
- Pages, screenshots, keys and verdicts are kept outside the repo (`~/Sites/.superskills-eval-reports-keep/judged-loop/`).
