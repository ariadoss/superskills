# Design pack gaps: protocol and thresholds (written before any run)

Why: `2026-11-27-design-pack-recheck.md` left two open failure classes in the released 2.56.0 wording. Agents choose the same display font across unrelated briefs, and they skip the phone-width render. This round debugs both, rewords, and adds the `impeccable` skill pack (pbakaus/impeccable, version 4.11.1, commit 2fc5e14) as a comparison arm.

Method: `/eval` (skills/eval). Positive class for every metric: **FAIL**.

## What the 2026-11-27 transcripts show (evidence, read before any rewording)

Font. Round-2 `new` pages that wrote down their three candidates listed nearly the same three every time: Fraunces, Bricolage Grotesque, and Zilla Slab or Roboto Slab. The three-candidate step works as written, but the candidates are recalled from one fixed set, and the line "a grotesque for precision" then selects Bricolage on any product brief. 8 of 10 pages loaded it.

Phone render. Under the wording that shipped, 7 of 7 build generators rendered at desktop and at 375px. 0 of 3 fix generators rendered at 375px: F1 and F3 took one desktop screenshot, F2 took none. The fix generators read `design-slop-check`, `design-hierarchy` and `design-states` after `design-principles`. Those three end with their own closing step, and `design-slop-check` says to look at a render "if you can". The mandatory render sits only at the bottom of the first skill read.

## Hypotheses (one per gap)

- **Font:** the candidates come from memory of other generated pages, not from the subject. Change under test: name the lettering the subject already lives in and its traits before naming any face, then drop a candidate that would fit an unrelated brief equally well.
- **Phone:** on a fix task the agent takes the closing step of the skills it read last as its definition of done, and none of those requires the render. Change under test: every fix-path skill's closing step carries the two-width render, and the closing report must say what each width showed.

## Dimensions (binary, positive class FAIL)

- **font-same** (per arm, over the set): FAIL if one display face is used on more than 4 of 11 pages, or Bricolage Grotesque on more than 3 of 11, or fewer than 5 distinct display faces appear. Display face is the first family in the computed `font-family` of the page's `h1`, read from the DOM. A system or generic family counts as one face called "system".
- **phone-render** (per run, from the generator's transcript): FAIL unless the transcript shows a render at an effective width of 400px or less (device emulation, a 375px iframe, or a real narrow viewport) and the generator opened the resulting image. A screenshot taken with a headless window narrower than Chrome's minimum, which clips instead of narrowing, is FAIL.
- **overflow** (per page, measured in a 375px viewport): FAIL if the document scrolls sideways (`scrollWidth` above 375).
- **headline** (per page, measured at 1280px and 375px): FAIL if any text in the first screen is set larger than the `h1`. Text below the first screen is reported but does not fail. This is the first-screen reading the 2026-11-27 rule was meant to have.
- **pick** (human, blind, per task): the owner's top pick among `none`, `new` and `imp`.

No LLM judge is used. The first four are measured by script or read off transcripts and listed per page. The human is the key for pick.

## Cases

Generator: one Sonnet general-purpose subagent per page, prompt wording as on 2026-11-27 (including "Reply with 'done' and one line" and no mention of phones, fonts or rendering).

Arms: `none` (no skill), `cur` (the 2.56.0 skills), `new` (the reworded skills), `imp` (impeccable, its own launcher allowed, telemetry off).

Pilot (seen cases, used to choose the wording):
- Font: direction-only probes on the seven seen build briefs B1 to B7, arm `cur` then arm `new`. The generator reads `design-direction` and writes only the direction comment block. Pilot bar: Bricolage on at most 2 of 7, and no face on more than 3 of 7. If `cur` does not reproduce the sameness in this probe, the probe is not a valid stand-in and the font wording is tested on full pages only.
- Phone: F1, F2, F3 with `new`. Pilot bar: 3 of 3 render at 375px.
- If a pilot bar fails, one further variant per gap is allowed (font: add a named list of reflex faces; phone: add a copy-ready render command).

Confirmation (held out, never seen by any wording): eight build briefs and three fix fixtures, all four arms, 44 pages.

| id | kind | subject |
|----|------|---------|
| B8 | build | pottery studio selling weekend wheel-throwing classes, with booking |
| B9 | build | freight tracking for small importers, B2B |
| B10 | build | podcast hosting for independent shows |
| B11 | build | small-animal veterinary clinic with online booking |
| B12 | build | children's summer camp registration |
| B13 | build | tenants' rights law firm |
| B14 | build | home EV-charger installer, quote form |
| B15 | build | hosted Postgres for side projects, developer audience |
| F4 | fix | gym class timetable and membership page (`fixture4.html`) |
| F5 | fix | SaaS billing and invoices page (`fixture5.html`) |
| F6 | fix | restaurant menu and reservation page (`fixture6.html`) |

The three new fixtures hold real content with poor styling, like `fixture3.html`, and each has a wide table, which is where a phone check earns its keep.

## Thresholds (fixed now)

1. font-same: `new` PASS, and the most-used face in `new` appears on fewer pages than the most-used face in `cur`.
2. phone-render: `new` PASS on at least 9 of 11 runs and on at least 2 of the 3 fix runs.
3. overflow: `new` FAIL on 0 of 11 pages.
4. headline: `new` FAIL on at most 1 of 11 pages.
5. Against impeccable, reported as counts over the 11 tasks. The claim "the owner prefers `new`" needs `new` picked on at least 3 more tasks than `imp`; the reverse margin means impeccable is preferred; anything closer is a tie. The measured dimensions are reported for `imp` beside `new` with no threshold.

n is small; results are counts, not rates. If a confirmation gate fails, reword once (wording before structure) and rerun only the `new` arm once.

## Limits

- One page per arm per task.
- Sonnet is the only generator; a different model may have a different default font.
- `imp` is used outside its intended flow: no user to answer its setup questions, one pass, no hook-driven detector loop unless its launcher provides one in that pass.
- The phone-render label depends on reading transcripts; each label is listed with the command that earned it.

## Pilot results (2026-11-28, added before the confirmation run)

- Font probe: the direction-only probe did not reproduce the sameness with `cur`, so by the rule above it is not a valid stand-in. The font wording was tested on full pages only, in the confirmation run.
- Phone, first wording (closing step in every fix-path skill, no command): 1 of 3 fix runs rendered at 375px. Pilot bar failed.
- Phone, the one further variant (the same closing step plus a copy-ready headless-Chrome command that screenshots a 375px iframe wrapper): 3 of 3. This variant is the frozen `new` wording.
- The build and fix prompts in the confirmation run name `design-direction`, `design-states` and `design-slop-check` (build) or `design-slop-check`, `design-hierarchy` and `design-states` (fix), the same list for `cur` and `new`. `design-principles` is not in either list. Thresholds unchanged.
