# Design pack against impeccable: protocol and thresholds (written before any run)

Why: on 2026-11-29 the owner's blind read of the 2026-11-28 pages put `imp` (pbakaus/impeccable 4.11.1) ahead of the reworded design-* skills: sole top on 4 tasks against 2, all three fix tasks, and the reworded arm named worst on two. This round finds out why, rewords, and tests the rewording against `imp` on tasks neither has seen. It also closes the two gaps still open: display-face fit and figures set larger than the headline.

Method: `/eval` (skills/eval). Positive class for every measured metric: **FAIL**.

## Evidence read before any rewording

From the owner's comments, the pages, and the direction notes the 2026-11-28 `new` runs wrote into their own files:

- **B8 pottery.** The owner picked `none` (warm serif, a pot drawn beside the headline, clay colours) because it "fits". The `new` run wrote: "Competitors: cream, serif, terracotta, 'earthy'. We differ", chose cobalt and orange, then took the type from "stamped maker's marks" and landed on Big Shoulders Display in capitals. The skill told it to differ from the category and to copy lettering literally; it did both and left the category.
- **B15 Postgres host.** `new` built a second metaphor on the product name (a motorcycle sidecar: bottle green, enamel yellow, wide Archivo). Owner: worst typography.
- **F6 restaurant.** The fix prompt names only slop-check, hierarchy and states. None of them asks what the business is. slop-check row 5 says to choose and load a named font and gives no basis, so the run set a northern Italian osteria in Bricolage Grotesque. `none` chose Cormorant Garamond; the owner liked that font best. `cur` (2.56.0) also chose Bricolage on F6, B8 and B15, so the misfit predates the 2026-11-28 type line.
- **F5 billing.** `imp` won for reading the brand from the name (Sprout: green, a drawn sprout mark). `new` did similar work with less of it; nothing in the fix-path skills asks for it.
- **First screen.** On B8 the owner could not tell what `new` or `imp` were about above the fold; `none` showed the pot beside the headline. `new` filled the first screen with a four-line headline.
- **Spacing.** The owner marked uneven spacing on `imp` B9 and touching buttons on `none` F6.
- **Figures.** Text below the first screen larger than the h1: `none` 3 pages, `cur` 3, `new` 5, `imp` 5 of 11, nearly all at 375px.

## Hypotheses

- **Fit before difference.** design-direction rewards being unlike the category ("so you can differ", the competitor-swap test, "mind the reflex"). The owner rewards a page that looks like the kind of business it is. Change: keep the cues a customer expects, differ in the particulars; test by covering the logo and copy.
- **Type by temperament.** "Headline large and tight" plus the literal-lettering step produce loud display type on quiet subjects. Change: say how the business should sound in three words, pick faces that sound like that, and treat heavy, condensed or all-caps type as a choice for subjects that shout.
- **The fix path has no subject step.** Change: slop-check starts by reading what the page is and whom it serves, and gives a directionless page a small direction: type and colour for that subject, the name as a wordmark with a drawn mark.
- **First screen.** Change: the first screen holds the name, what it is, a picture of the subject and the action; a headline that fills it alone fails.
- **Figures.** Change: a price or statistic is never larger than the headline, checked at 375px.

## Dimensions

Measured by script or read off transcripts (binary, positive class FAIL):

- **font-same** (per arm): FAIL if one display face is on more than 4 of 11 pages, or fewer than 5 distinct faces appear. Display face is the first family in the computed `font-family` of the `h1`.
- **phone-render** (per run, from the transcript): as on 2026-11-28.
- **overflow** (per page, 375px viewport): FAIL if the document scrolls sideways.
- **headline** (per page, 1280px and 375px): FAIL if any first-screen text is larger than the `h1`.
- **figure** (per page, 1280px and 375px): FAIL if any text below the first screen is larger than the `h1`.

Human, blind:

- **pick** (per task): the owner's single best letter among `none`, `new`, `imp` on a shuffled A/B/C page. The letter is written down before the key is opened. A task where the owner names two, or none, counts for no arm.
- **worst** (per task, optional): the letter the owner calls worst.

No LLM judge decides anything. A subagent screen may be used in the pilot only, and only if, shown the 2026-11-28 pages blind with the owner's stated criteria, it reproduces at least 5 of the owner's 7 sole picks (B8 `none`, B12 `new`, B13 `new`, B14 `imp`, F4 `imp`, F5 `imp`, F6 `imp`).

## Cases

Generator: one Sonnet general-purpose subagent per page, prompt wording as on 2026-11-28. Build prompts name design-direction, design-states and design-slop-check; fix prompts name design-slop-check, design-hierarchy and design-states. `imp` runs with its own launcher, telemetry off, as before.

Pilot (seen tasks, used to choose the wording): B8, B14, B15, F4, F5, F6 with the candidate wording. One further variant is allowed after the pilot. Then the wording is frozen.

Confirmation (held out, written before the wording, never run): three arms (`none`, `new`, `imp`), 33 pages.

| id | kind | subject |
|----|------|---------|
| B16 | build | "Marlow & Stem", a florist taking wedding flower enquiries |
| B17 | build | "Tallybook", bookkeeping and tax returns for freelancers, fixed monthly fee |
| B18 | build | "Gritstone", an indoor climbing gym selling day passes and intro classes |
| B19 | build | "Tidewater", an open-source time-series database, developer audience, with install and a query example |
| B20 | build | "The Wren", a six-room guesthouse on the coast, with a booking request form |
| B21 | build | "Spoke & Sprocket", a neighbourhood bike repair shop, book a service |
| B22 | build | "Evensong Hospice", a hospice charity, one action: donate |
| B23 | build | "Pennywise Pair", a budgeting app for couples, consumer subscription |
| F7 | fix | dental practice treatments and fees page (`fixture7.html`) |
| F8 | fix | team and permissions settings page of a project tool (`fixture8.html`) |
| F9 | fix | independent bookshop events and opening hours page (`fixture9.html`) |

The three fixtures hold real content with poor styling and a wide table, like fixtures 4 to 6.

## Thresholds (fixed now)

1. **Against impeccable.** "The owner prefers `new`" needs `new` as sole pick on at least 3 more tasks than `imp`. The reverse margin means impeccable is preferred. Anything closer is a tie. No public claim of beating impeccable without the first.
2. **Fix tasks.** `new` is the sole pick on at least as many of the three fix tasks as `imp`.
3. **Worst.** `new` is called worst on at most 1 of 11.
4. font-same: `new` PASS.
5. phone-render: `new` PASS on at least 9 of 11 runs and at least 2 of the 3 fix runs.
6. overflow: `new` FAIL on 0 of 11.
7. headline: `new` FAIL on at most 1 of 11.
8. figure: `new` FAIL on at most 2 of 11.

Shipping the rewording needs 3 to 8 and no loss on 1 (a tie or better). n is small; results are counts. If a gate fails, reword once (wording before structure) and rerun only the `new` arm once.

## Limits

- One page per arm per task; one owner; Sonnet is the only generator.
- `imp` runs outside its intended flow, with no user to answer its setup questions.
- The owner's taste is the key. A rewording tuned to these comments may not carry to another reader.

## Pilot result (2026-11-29, added before the confirmation run)

The first candidate wording ran on the six seen tasks, one page each. Measured: no page scrolls sideways at 375px, no first-screen text above the headline, no figure above the headline at either width. Display faces: Young Serif (pottery), Cormorant Garamond (restaurant), Barlow Condensed (gym), IBM Plex Sans (billing), Schibsted Grotesk (EV charger and Postgres host). The pottery page shows a drawn pot beside the headline; the billing page keeps a drawn sprout mark; the Postgres page drops the motorcycle. All six runs rendered at 375px. Several looked only at the top of each render.

No further variant was used. This wording is frozen as `new` for the confirmation run. No subagent screen was used. Thresholds unchanged.
