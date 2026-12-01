# Design pack against impeccable, judged loop: protocol and thresholds (written 2026-11-29, before any judge or page ran)

Why: the third round tied (three sole picks each, `2026-11-30-design-pack-vs-impeccable.md`). The owner then asked for two to three rewording loops judged without the owner, using the owner's stated likes and dislikes plus design principles (Bret Victor's "Magic Ink" among them), and to be shown the result once the reworded skills win consistently.

This replaces "no LLM judge decides anything" for this round only, at the owner's request. A judge's verdict is a stand-in for the owner's eye, not the owner's pick. Nothing ships and no public claim is made on it.

Method: `/eval`. Positive class for measured metrics: **FAIL**.

## Judge

One fresh Sonnet subagent per task. It sees only screenshots of the three pages (desktop first screen, whole desktop page, whole phone page, phone first screen) under letters X, Y, Z reshuffled from the letters the owner saw, the one-line brief, and a rubric made from the owner's own comments. It never sees arm names, source, or reports. It gives a forced best, a `clear` flag, a second and a worst.

**Calibration (before the judge is used).** Run it on the 22 tasks of 2026-11-29 and 2026-11-30. Answer key: the owner's 13 sole picks (B17 `imp`, B18 `imp`, B19 `imp`, B20 `none`, B21 `imp`, B22 `new`, B23 `imp`, B24 `imp`, B26 `new`, B27 `imp`, B28 `imp`, B31 `new`, F10 `new`).

- Trust bar: the judge's forced best equals the owner's pick on at least 9 of 13.
- Direction: on its misses and on the nine unpicked tasks, count how often it names `imp`, `new`, `none`. Report it. If it names one arm on at least 7 of the 9 unpicked tasks, it leans that way and the rubric is fixed before use.
- One rubric revision is allowed if the bar is missed. The rubric examples never quote a page from a task the judge then grades.

**In the loops.** Two judges per task with different letter orders. A task counts for an arm only when both name it best. Otherwise it counts for no arm.

## Loops

Tuning set: B24 to B31, F10 to F12. The `imp` and `none` pages of 2026-11-30 are reused; only `new` is rebuilt each loop. At most three loops.

Scripted gates on `new`, every loop: overflow 0 of 11; hidden 0; **edge** 0 (new: FAIL if any visible text sits closer than 8px to the left or right edge of a 375px screen); headline at most 1; figure at most 2; font-same PASS.

A loop wins when every gate passes and `new` takes at least 3 more tasks than `imp`.

## Confirmation

Eleven fresh tasks (eight builds, three fixes), briefs written before the last wording is run on them, three arms built fresh, same gates, same judge. "Consistently" means: the last wording wins its tuning loop **and** wins the fresh set by the same margin of 3. Anything less is reported as it is.

## Limits

- The judge is tuned to one reader's comments and is the same model family as the generator.
- The tuning set has been seen by the owner and by me; only the fresh set is a test.
- `imp` runs outside its intended flow, as before.

## Calibration result (2026-11-29, added before any loop page was built)

22 judges, one per task, rubric unrevised. Forced best equals the owner's sole pick on **11 of 13** (bar: 9). Misses: B20 (owner `none`, judge `imp`, called clear) and B21 (owner `imp`, judge `new`, called not clear). On the nine unpicked tasks the judge named `new` 5, `imp` 3, `none` 1, under the lean limit of 7. Over all 22: `imp` 11, `new` 10, `none` 1. The judge is used as written.

Starting point on the tuning set with the frozen third wording, one judge per task: `imp` 5 (B24, B25, B27, B28, B29), `new` 6 (B26, B30, B31, F10, F11, F12).

Clarifications fixed now:

- **edge**, as scripted (`edge.py`): text inside a horizontally scrolling box, fixed elements, SVG text and off-screen skip links (right edge below 0) are not counted.
- **wrap** (reported, not gated): a button or button-styled link whose label breaks onto two lines at 375px.

## Confirmation briefs (written 2026-11-29 while loop 1 pages were still building; no wording was changed with them in view)

| id | kind | subject |
|----|------|---------|
| B32 | build | "Ember & Ash", a wood-fired pizza restaurant; include the menu and a table booking form |
| B33 | build | "Northlight Dental", a family dental practice; one action: book a check-up |
| B34 | build | "Hopscotch Nursery", a day nursery for children under five; include a visit booking form |
| B35 | build | "Quillfeed", an open-source log shipping agent, developer audience; include an install command and a config example |
| B36 | build | "Tidepool Kayaks", sea kayak hire and guided trips; include prices and a booking request form |
| B37 | build | "Lanternhouse", an independent cinema; include this week's films and ticket booking |
| B38 | build | "Marrow & Vale", a funeral director; one action: speak to someone now |
| B39 | build | "Brewcrate", a monthly coffee subscription; include pricing and a sign-up form |
| F13 | fix | passenger ferry timetable and fares page (`fixture13.html`) |
| F14 | fix | notification settings screen of a parcel-tracking tool (`fixture14.html`) |
| F15 | fix | hair salon price list and booking page (`fixture15.html`) |

Same spread as before: grave or careful subjects (B33, B38), loud or playful ones (B32, B34, B37), places and things to hire (B36), a developer tool (B35), a subscription (B39), one work screen (F14).

Clarification added during loop 1, before any loop verdict was read: the edge script also skips text inside a box clipped to 2px or less (headings kept for screen readers only). Without it, three loop-1 fix pages were flagged for table headings no one can see. With the filter on, the frozen wording's B25 (text touching the phone edge, the fault the owner saw) is still flagged; its F11 is not, so that earlier flag was hidden headings too, not a cut-off table.

## Loop 1 result (2026-11-29, added before any confirmation page was built)

Gates on `new`: overflow 0, hidden 0, edge 0, headline 1 (F11, limit 1), figure 1 (B31, limit 2), font-same PASS (nine distinct faces, none on more than two pages). Two judges per task: both name `new` on 7 (B25, B26, B30, B31, F10, F11, F12), both name `imp` on 3 (B27, B28, B29), split on 1 (B24). Margin 4, bar 3: loop 1 wins. No second loop is run. The loop-1 wording is frozen for the confirmation set; thresholds unchanged.

## Amendment: the confirmation run moves to a different model (2026-11-29, written before any page or verdict of the new run exists)

Claude Code reached its five-hour usage limit at 15:19 ET while the first confirmation builds were running. Nine of the 33 pages finished, ten were left part-written by agents that were cut off, and fourteen were never launched. The owner asked for the run to be finished from ZCode, whose subagents run on GLM-5.4 (Z.AI), not Sonnet.

Filling the gaps with a second model would mix generators inside each arm, and unevenly: six `new` pages against one `imp` page were finished by Sonnet. A stronger generator on more of our pages would inflate our count, so that design is not run. Instead:

- All 33 confirmation pages are built fresh by GLM-5.4 in a new root (`CZ`). The part-finished set is set aside and no page from it is judged.
- Briefs, the frozen loop-1 wording, the scripted gates, the win margin (3, both judges agreeing) and the judge rubric text are unchanged.
- The Sonnet judge calibration (11 of 13) does not carry over to a different judge model. The GLM-5.4 judge is calibrated first, on the same 22 tasks, the same screenshots and the same 13 owner picks, with the same trust bar (9 of 13), the same lean rule and the same single allowed rubric revision. Its result is recorded below before any confirmation verdict is read.
- At most ten subagents run at once (the owner lowered the cap from 20 to 10 today).

Limit this adds: the tuning loop was won with Sonnet as generator and judge, and the fresh set is tested with GLM-5.4 as both. "Consistently" would rest on two generator-and-judge pairs, not one, and the report says so either way.

## Calibration of the GLM-5.4 judge (2026-11-29, recorded before any confirmation page was measured or judged)

22 judges, one per task, on the same screenshots and letters the Sonnet judge saw, rubric unrevised. Forced best equals the owner's sole pick on **9 of 13** (bar: 9). Misses: B20 (owner `none`, judge `imp`, called clear), B21 (owner `imp`, judge `new`, clear), B22 (owner `new`, judge `none`, clear) and B26 (owner `new`, judge `imp`, clear). On the nine unpicked tasks the judge named `imp` 4, `new` 4, `none` 1, under the lean limit of 7. Over all 22: `imp` 13, `new` 7, `none` 2. It named the same page as the Sonnet judge on 19 of 22 (differs on B22, F7, B26). The judge is used as written.

One slip against this amendment: eleven subagents ran at once for about seven minutes from 15:51, one over the cap of ten. No verdict or page depends on it.

The confirmation pages are measured and tiled per task as their three pages finish (`confirmZh.sh`, `mkjudgeZ.py`), so judges start before the last page is built. The letters come from the same two seeded shuffles as `confirmZ.sh` (seed 77 for A, B, C; 303 and 404 for X, Y, Z), checked equal for the full list and for subsets.

## Stop: the ZCode plan's usage limit (2026-11-29, 17:05 ET)

The Z.AI plan behind the ZCode run reached its five-hour limit at 17:05 ET. The error gives the reset time as 2026-11-30 09:21. Nine builders were cut off mid-build, after 30 to 90 minutes each; the tenth was stopped at 17:11 with no page written. None of the 33 confirmation pages is known to have finished. No confirmation page was measured, tiled or judged. One tooling run of `confirmZh.sh` on the three unfinished B34 pages was made to check the script, and every file it wrote was deleted.

The part-written pages under `CZ` are not to be judged. They are unfinished, and no task has all three arms.

What stands from the ZCode run: the judge calibration above (9 of 13). What does not exist: any confirmation verdict, on any model.

To resume under this amendment, rebuild all 33 pages from scratch (discard `CZ`) and run `confirmZh.sh` or `confirmZ.sh` as written. The Sonnet route also still stands: the Claude Code session's own `C1` set, which carries no model caveat.

## Resume (2026-11-29, 17:20 ET, before any new page existed)

The owner asked for the ZCode run to continue. At 17:16 the plan admitted subagents again, so the allowance appears to refill once heavy use stops. The request ID on the error carries a Beijing-time stamp, which puts the full window reset at about 20:21 ET.

The set is rebuilt from scratch in a new `CZ`. Builders start three at a time, and more are added only while none fails. A build the limit cuts off is relaunched from scratch and its part-written page discarded; no page from a cut-off build is measured or judged. The six part-written pages of the first attempt are kept outside the repo for reference only.

## Claude Code resumes `C1` (2026-11-29, 18:40 ET, before any `C1` or `CZ` page was measured or judged)

Claude Code's limit reset at 18:30 and the session resumed. It finishes its own `C1` set on Sonnet, builders and judges alike (the session model is now Opus 5.5; every subagent stays on Sonnet, the model the judge was calibrated on). The ZCode `CZ` run is left alone.

- **Which run decides "consistently":** `C1`, because it matches the tuning loop's generator and the 11-of-13 judge. A finished `CZ` run is reported beside it as a second-model replication. Both results are reported, whatever each says.
- **State of `C1` at the reset:** nine builders handed back "done" (`new` B32, B33, B35, F13, F14, F15; `imp` F13; `none` B32, B33). Fifteen were cut off by the limit (`new` B34, B36, B37, B38, B39; `imp` B32 to B39, F14, F15). Nine were never launched (`none` B34 to B39, F13 to F15; their fix files are still untouched fixture copies).
- **Cut-off rule, one rule for all arms:** a builder the limit cut off is resumed once with a bare "continue" and finishes its own run. If it cannot continue, its page or folder is cleared and it is rebuilt from scratch. This differs from the from-scratch rule the ZCode run set for itself. A page counts only when its builder hands back "done".
- **No second pass:** finished builders are not messaged again, including `new` runs that reported partial phone checks; those pages are measured as they stand.
- At most ten subagents at once.

## `C1` result (2026-11-29, 19:55 ET)

All 33 builders handed back "done". Gates on `new`: overflow FAIL 1 (F14, nav row 526px wide at 375px), edge FAIL 1 (B35, code lines clipped at the right), headline 1, figure 2, hidden 0, font-same PASS. Two judges per task: both name `new` on 7, both name `imp` on 3 (B32, B35, B36), split on 1 (B37). The margin of 3 is met; two gates are not. Under the rule above, `C1` does not confirm the win, and "consistently" is not met. Details: `2026-12-01-design-pack-judged-loop.md`.

## The ZCode run stops for good (recorded 2026-11-30 02:40 ET)

The ZCode `CZ` rebuild hit the Z.AI plan's limit again at 18:26 ET on 2026-11-29. All ten running builders failed, no `CZ` page finished, and nothing was written after that. It cannot be finished from Claude Code (it needs GLM-5.4), and rebuilding it on Sonnet would repeat `C1`. It is dropped; there is no second-model replication. Clock times in this file after 18:40 ET on 2026-11-29 were written from estimates and may be off by about an hour; from here on every time comes from `date`.

## Loop 2 (written 2026-11-30 02:45 ET, before any loop-2 wording or page exists)

The owner allowed two to three loops; this is the second. `C1` is spent as a test, so it becomes the tuning set.

- **Tuning set:** the eleven `C1` tasks (B32 to B39, F13 to F15). Only `new` is rebuilt, in a new folder; the `C1` `none` and `imp` pages and their screenshots are reused as they stand. Fix builders get a fresh copy of the fixture.
- **Fresh confirmation set:** eleven new tasks, written below before the new wording is drafted. Three arms, all 33 pages built fresh. Two judges, seeds 303 and 404.
- **Gates, margin and judge are unchanged.** Gates on `new`: overflow 0, hidden 0, edge 0, headline at most 1, figure at most 2, font-same PASS. Margin: `new` on at least 3 more tasks than `imp`, counting only tasks where both judges agree. "Consistently" means the tuning set and the fresh set both pass.
- **Order:** the fresh set runs only if the tuning set passes every gate and the margin. If the tuning set fails, at most one further wording (loop 3) is tried on the same tuning set, and then the fresh set runs on whatever is frozen, with the result reported as it falls.
- **What the wording targets:** the `C1` failures, which were all phone faults (a nav row wider than the phone, code clipped instead of scrolled, wrapped button labels on six of eight builds). The change is a phone check builders run and read, placed in skills both prompt kinds load. A wording change aimed at the three `imp` wins (one loud idea carried the length of the page) may go in too.
- **The phone check script** is fixed now and is what the builders get. On the `C1` pages it reports: `new` F14 (nav 526px wide) and B35 (code clipped and at the edge), and wrapped buttons on B32, B34, B36, B37, B38, B39; `imp` B35 and B38 (no side padding) and two wrapped buttons; `none` B35. It is a builder's tool; the gates are still measured by the same scripts as before.

Fresh confirmation tasks:

| id | kind | subject |
|----|------|---------|
| B40 | build | "Saltmarsh Oysters", an oyster farm with a shop and farm tours; include tour times and a booking form |
| B41 | build | "Kestrel CLI", an open-source command-line tool for database migrations, aimed at developers; include an install command, a usage example and a short changelog |
| B42 | build | "Halcyon Hospice at Home", end-of-life nursing at home; one primary action: talk to a nurse |
| B43 | build | "Pebble & Pine", a toddler music class; include class times and a trial-class booking form |
| B44 | build | "Ironbark Climbing", an indoor bouldering gym; include prices, opening hours and a first-visit sign-up |
| B45 | build | "Ledgerly", bookkeeping for freelancers, a consumer software subscription; include three plans and a sign-up form |
| B46 | build | "The Gilded Lily", a cocktail bar; include the menu and table reservations |
| B47 | build | "Moss & Mortar", a stonemason restoring old buildings; one primary action: request a survey |
| F16 | fix | a dog-grooming salon's services and prices page (`fixture16.html`) |
| F17 | fix | the API keys and usage screen of a developer platform, with a top navigation row and code samples (`fixture17.html`) |
| F18 | fix | a village hall's events and room-hire page (`fixture18.html`) |

Correction (2026-11-30 02:44 ET, still before any loop-2 wording or page): the "wrapped buttons" listed above for `new` B32 to B39 were false. The first draft of the phone check, like `edge.py`, counted a button as wrapped when it held a second block (a hidden spinner, a day stacked over a date). Screenshots show one-line labels. The fixed check reads each run of text on its own. On `C1` it now reports `new` F14 and B35 only; `imp` B33, F15 (wrapped labels), B35 and B38; `none` B35. `edge.py` keeps its old wrap count, which was reported and never gated.

## Loop 3 (written 2026-11-30 04:02 EST, after the `C2` result and the owner's go-ahead, before any loop-3 page exists)

`C2` passed the margin (7) and failed one gate: hidden on B46. The owner chose one more loop and a new fresh set. This is the third and last loop the owner allowed.

- **Wording `newI`** = `newH` plus: the phone check now also prints a HIDDEN line when more than 15% of the page's text is at `opacity: 0` or `visibility: hidden` at load, measured after running fades are jumped to their end state (B46's fade-out ran under a virtual clock that did not advance, so an unsettled check read it as visible); design-slop-check names the HIDDEN line and its fix; design-direction step 8 says every section is visible in the phone capture, with or without script. The design-states line banning scroll reveals was already in `newH` and is unchanged. On the 33 `C2` pages the new check flags only `new` B46 (83%, matching `hidden.py`); it also flags the third round's `imp` B31 (74%).
- **Tuning set:** the eleven `C2` tasks. Only `new` is rebuilt, on `newI`, in a new folder; the `C2` `none` and `imp` pages, screenshots and letters are reused. Judge seeds 707 and 808.
- **Fresh confirmation set `C3`:** the eleven tasks below, written now, after `newI` was frozen. Three arms, all 33 pages built fresh. Judge seeds 303 and 404. `imp` copies keep their `assets/` folder.
- **Gates, margin and judge are unchanged.** "Consistently" means the loop-3 tuning set and `C3` both pass every gate and the margin of 3. The fresh set runs whether or not the tuning set passes, and the result is reported as it falls. No further wording after this loop.

Fresh confirmation tasks:

| id | kind | subject |
|----|------|---------|
| B48 | build | "Copperline", a roller disco rink; include session times and ticket booking |
| B49 | build | "Fathom", an open-source image resizing library, developer audience; include an install command, a code example and a benchmark table |
| B50 | build | "Clearwater Debt Advice", a free debt advice charity; one primary action: talk to an adviser |
| B51 | build | "Big Top Tumblers", circus skills classes for children; include class times and a trial-class booking form |
| B52 | build | "The Lamp Room", a bed and breakfast in a converted lighthouse; include rooms with prices and a booking request form |
| B53 | build | "Rootstock", a monthly houseplant subscription, consumer; include three plans and a sign-up form |
| B54 | build | "Hartley & Finch", a solicitor for wills and probate; one primary action: book a free call |
| B55 | build | "Meeple Hall", a board game café; include opening hours, table prices and a table booking form |
| F19 | fix | a public library's opening hours and membership page (`fixture19.html`) |
| F20 | fix | the expense approvals screen of an expenses tool, with a top navigation row (`fixture20.html`) |
| F21 | fix | a farm shop's weekly veg box page (`fixture21.html`) |

Spread: grave or careful (B50, B54), loud or playful (B48, B51, B55), a place to stay (B52), a developer tool (B49), a subscription (B53), one work screen (F20).

## The run moves to ZCode for what remains (written 2026-11-30 05:45 EST, before any new page or verdict exists)

Claude Code's usage limit cut the run at 04:14 ET with loop 3 nearly done and C3 part-built. What remains runs from ZCode, whose subagents run on GLM models; no Sonnet subagent is reachable from it. What the limit left behind, verified from the files on disk:

- L3 (`newI`, tuning set): all 11 `new` pages built (Sonnet) and measured; every gate passes; seed-707 judge has all 11 verdicts, seed-808 has 8 (B40-B47). Missing: 808's F16, F17, F18.
- C3: 20 of 33 pages exist (Sonnet). Complete three-arm sets: B48, B49, B50, F19, F20, F21. B51 has `new` and `imp` only. B52-B55: nothing.

Rules for finishing, fixed now:

- **No task is judged across two builder models.** The remaining C3 pages are built by GLM-5.4, and B51's finished `new` and `imp` pages are set aside unjudged, so B51 is rebuilt on all three arms by GLM-5.4. Result: B48-B50 and F19-F21 are three-arm Sonnet tasks (6), B51-B55 are three-arm GLM-5.4 tasks (5). Every task's three arms share one builder model, which is what the CZ amendment above actually requires (it refused a judged comparison whose arms within one task came from different generators); it stops short of the CZ amendment's all-33-fresh rule because six tasks were already finished on all three arms by the one model.
- **Judge model.** The three missing L3-808 verdicts and all 22 C3 verdicts are GLM-5.4, the judge calibrated above (9 of 13 on the owner's sole picks). L3's per-task judge pair is Sonnet+Sonnet on eight tasks and Sonnet+GLM-5.4 on three (F16-F18); C3's pair is GLM-5.4+GLM-5.4 throughout. All of this is stated in the report.
- **Set-aside pages** (Sonnet `new` B51, `imp` B51) are kept outside the repo for reference only; nothing from them is measured or judged.
- Builders and judges are fresh subagents. At most ten at once. A build the plan's usage limit cuts off is resumed once with a bare "continue"; if it cannot continue, its page is cleared and it is rebuilt from scratch. A page counts only when its builder hands back "done".
- Gates, margin, judge seeds, briefs and the rubric are unchanged. "Consistently" is reported across the two builder-and-judge pairs as it falls. No further wording after this loop either way.

## The run returns to Claude Code (written 2026-11-30 12:30 EST, before any C3 verdict exists and before any page below is built)

The owner handed the run back to Claude Code at 12:25 ET. The ZCode amendment above rested on a miscount: F19, F20 and F21 were never built on any arm (all nine files are byte-identical to `fixture19-21.html`). In seven hours the GLM-5.4 subagents finished `new`, `none` and `imp` B51 and `new` and `none` B52, and no C3 verdict was written. Nobody has looked at those GLM pages.

Rules for finishing, fixed now:

- **C3 goes back to one builder model and one judge model, Sonnet, as written for C3 above.** The GLM-5.4 C3 pages (B51 on three arms, B52 on two) are set aside unjudged and kept outside the repo for reference only; nothing from them is measured or judged.
- **B51** uses the Sonnet `new` and `imp` pages the ZCode amendment set aside (both builders had handed back "done"); `none` B51 is built now on Sonnet.
- **B52 to B55 and F19 to F21** are built now on Sonnet on all three arms, from the prompts already on disk (`C3/<arm>/<task>.prompt`), pasted exactly.
- **All 22 C3 verdicts are Sonnet**, seeds 303 and 404, as in C1 and C2. Sonnet is the judge calibrated at 11 of 13 on the owner's sole picks.
- L3 stands as decided: its seed-808 F16, F17 and F18 verdicts are GLM-5.4, and the report says so.
- Everything else (gates, margin, briefs, rubric, ten subagents at once, the "continue once" resume rule, a page counts only when its builder hands back "done") is unchanged.
