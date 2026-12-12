# Design pack against impeccable, third round: results (run 2026-11-29)

Protocol and thresholds: `2026-11-30-design-pack-vs-impeccable-PREREG.md`, written before any confirmation page was built. Positive class for every measured metric: FAIL.

## What was run

Eleven held-out tasks (eight build briefs B24 to B31, three fix fixtures F10 to F12), three arms, one Sonnet subagent per page, 33 pages. Arms: `none` (no skill), `new` (the third wording, frozen after the pilot), `imp` (pbakaus/impeccable 4.11.1, own launcher, telemetry off). Every page was measured by script at 1280px and 375px. The phone-render label was read off each run's report. No run stalled and none was rerun.

## Measured results (counts over 11 pages)

| | `none` | `new` | `imp` |
|---|---|---|---|
| Most-used display face | Iowan Old Style, 4 | Young Serif, 2 | Bricolage Grotesque, 3 |
| Distinct display faces | 5 | 10 | 8 |
| overflow FAIL | 1 (B27) | 1 (B27) | 1 (F11) |
| headline FAIL | 1 (F11) | 0 | 0 |
| figure FAIL | 2 (B31, F11) | 1 (B31) | 1 (B27) |
| hidden FAIL | 0 | 0 | 1 (B31, 74% of text) |
| phone-render FAIL | 11 (no run opened a browser) | 0 | not stated on 6 |

Desktop headline on the eight builds: `new` 95 to 136px, `imp` 79 to 146px, `none` 61 to 83px. Phone: `new` 44 to 56px. On the billing screen (F11) `new` set a 40px title, `imp` 26px, `none` 18px.

Thresholds on `new`:

4. font-same: PASS. Ten distinct faces, none on more than two pages.
5. phone-render: PASS on 11 of 11 and 3 of 3 fix runs. Eight of the eleven looked only at part of the phone render or did not render again after a last edit.
6. overflow: **NOT MET.** B27 (Latchkey) is 417px wide at 375px. A drawn key in the hero runs past the right edge and nothing clips it. The limit was 0.
7. headline: 0 of 11 FAIL.
8. figure: 1 of 11 FAIL (B31, a 64px wordmark below a 44px phone headline). Limit 2.
9. hidden: 0 of 11 FAIL.

## Owner's blind pick

The owner gave comments per task. My reading of the letters was written down before the full key was opened (the key for B24 to B28 had been seen by accident while checking the folder; the owner had not seen it). Both are kept outside the repo.

| Task | Owner's read | Top | Last |
|---|---|---|---|
| B24 bakery | all good; `imp` most designed, `new` second; `none` nicest colours but most generic | `imp` | `none` |
| B25 immigration law | `imp` most designed; `new` "most professional", something someone would actually use, better colours and red buttons, but no side padding on iPhone; `none` most generic | none (two named) | `none` |
| B26 soft play | `new` best; `none` and `imp` wrap a button on phone; `imp` reads for older children | `new` | |
| B27 feature flags | `imp` clearly; `new` interesting, likes the key idea; `none` super generic | `imp` | `none` |
| B28 campsite | `imp` best, `new` second; `none` has a good hero and is otherwise generic | `imp` | `none` |
| B29 jazz club | all reasonable; `none` best colours; `new` and `imp` more designed | none | |
| B30 counselling | all three generic | none | |
| B31 gardening kit | `new` the most cohesive; `none` a little generic but beautiful; `imp` interesting but unfinished | `new` | `imp` |
| F10 vet prices | all generic; `new` best | `new` | |
| F11 billing screen | all acceptable, boring | none | |
| F12 pool timetable | `imp` and `new` the most interesting, hard to choose; `none` super generic | none (two named) | `none` |

Sole tops: `new` 3, `imp` 3, `none` 0, five tasks with no single pick.

1. Against impeccable: **TIE.** Three sole picks each; the margin for "the owner prefers `new`" was three more. No claim of beating impeccable.
2. Fix tasks: MET. `new` 1 (F10), `imp` 0.
3. Worst: MET. `new` was last on 0 of 11. `none` was last on five, `imp` on one.

The wording does not ship on this result: threshold 6 failed.

## What changed since 2026-11-29

- Sole picks went from `imp` 5, `new` 1 to three each. `new` was at the bottom on two tasks then and on none now.
- The owner's word for `new` moved from "generic" to "second most designed", "most professional", "interesting", "most cohesive". Where he still said generic (B30, F10, F11) he said it of all three arms.
- `imp` kept its lead where it built a whole drawn world (order form, switchboard, orienteering map). `new` won where the idea stayed close to what the customer expects (soft play, a children's kit, a vet).
- The fault the owner saw on `imp` B31 ("didn't finish") is the hidden-content fault the script flagged: sections fade in on scroll.

## Faults on `new` to fix before another round

- **Pictures that bleed past the edge.** B27's key is meant to run off the right side and makes the page scroll sideways on a phone. The new wording asks for a picture at page size and does not say to clip it.
- **Phone side padding.** The owner saw B25 with no left and right margin on iPhone. Not caught by any scripted check.
- **Partial phone checks.** Eight runs looked at only part of the phone render or skipped the render after a last edit.
- **Quiet subjects.** The counselling page (B30) read as generic on all three arms, at a 136px Cormorant headline. Size alone does not carry a grave subject.

## Limits

- One page per arm per task; counts, not rates. One owner. Sonnet is the only generator.
- Third wording tuned to one reader's comments; the pilot went one variant past its own rule (recorded in the protocol).
- `imp` ran outside its intended flow: nobody answered its setup questions and every run skipped its decision page, finish reviewer and DESIGN.md steps.
- Five tasks produced no single pick, so the tie rests on six.
- Pages, screenshots, measurements, the key and the reading are kept outside the repo.
