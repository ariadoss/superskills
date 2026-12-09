# D-A results: design pack vs frontend-design

Pre-registration: `2026-12-08-da-PREREG.md`. Thresholds unchanged. The judge is a Sonnet subagent and stays advisory until the owner agrees with it on 6 of 6 (reading 9). No owner pick has happened yet, so nothing here is an adopt decision.

## Baseline stage (none vs pack, 12 pages each)

- Scripted page gates: both arms 12 of 12 clean (Wilson [0.758, 1.0]), no honesty flags, both controls pass.
- Tells: 4 of 12 pages in each arm carry two or more tells. Pack therefore has headroom and the ceiling stop (reading 10) does not fire.
- Judge, pack vs none: pack wins 12 of 12 (Wilson [0.758, 1.0], Newcombe [0.657, 1.0]).
- Selection gate: pass. Near-miss probes 7 of 7 correct. Of four non-design probes, none picked a design skill (nd-failing-test picked debug, nd-pdf-summary picked pdf).

## Candidate stage (12 pages per arm, 25 judge rows, none missing)

| Arm | Clean pages | Pages with 2+ tells | Page-gate fails | Scripted all pass |
|---|---|---|---|---|
| fd | 12 | 0 | 0 | yes |
| none | 12 | 4 | 0 | no |
| pack | 12 | 4 | 0 | no |
| pack+fd | 10 | 0 | 2 (edge) | no |
| pack' | 12 | 1 | 0 | yes |

Judge tallies (advisory):

- pack vs fd: pack 11, fd 1 (Newcombe [0.451, 0.930]). The margin of 10 clears the "3" bar, but the gate reads fail because pack does not pass every scripted gate (reading 2: at most 3 of 12 pages with 2+ tells; pack has 4).
- pack vs none: pack 12, none 0.
- pack+fd vs pack: pack+fd 0, pack 6, 6 ties. Fail.
- pack' vs pack: pack' 3, pack 5, 4 ties. Fail (needs 6 wins, at most 2 losses), and card_kit rose above 0.10 (3 of 12 pages).
- Drop-missing run matches the full run, since nothing is missing.
- Selection gate on the candidate catalogue: pass, same 7 of 7 and 0 design picks on non-design probes.

## Reading

- Pack beats no skill on the judge, 12-0, and beats frontend-design 11-1. The scripted tell count is the weak spot: frontend-design produced zero tells, pack produced two-plus tells on 4 of 12 pages (eyebrow labels, middots, mono labels).
- Neither pack' nor pack+fd is an adopt: pack' loses to pack on the judge and raises card_kit; pack+fd fails the edge gate on two pages and loses to pack.
- The "pack beats fd" reading needs the owner's blind pick. The sheet is at `evals/da-KEY/sheets/da-pack-vs-fd/index.html` (key stays hidden).

## Known gaps

- The skill-call check (parsing subagent transcripts for `Skill` tool_use) ran only on the baseline (no skill calls). The candidate transcripts were lost when the session changed, so that check is not done for the candidate rows.
- frontend-design version mismatch: plugin reports 1.1.1, the pinned copy is commit c82f95b.
- The pilot needed one harness fix (contrast probe reads oklch colours through a canvas), recorded in the PREREG amendment.
- One build (r8d1c5b3fa6) took about 41 minutes.
- Judge is uncalibrated; every judge number above is advisory.

## Owner decisions needed

1. Fill in the pack-vs-fd blind sheet, then calibrate the judge against it.
2. Decide whether the 4-of-12 tell rate in pack is worth a targeted fix (the tells are eyebrow, middot, mono label).

## Addendum: owner blind picks, pack vs frontend-design (6 pages)

Owner picks, unblinded: pack 4, frontend-design 0, no preference 2. No page ticked "metaphor takes over".

| Page | Owner | Judge |
|---|---|---|
| brackwater-flood | pack | pack |
| gustfest | pack | pack |
| keelson-cover | pack | pack |
| puddlejump-boots | pack | pack |
| grantdesk | no preference | pack |
| sprinkle-chores | no preference | frontend-design |

- Judge agrees with the owner on 4 of 6 (Wilson [0.30, 0.90]). Reading 9 needs 6 of 6, so the judge stays uncalibrated and advisory. Both misses were pages the owner called a tie.
- The owner never picked frontend-design, so the one judge loss for pack (sprinkle-chores) did not hold up.
- Owner margin is +4 for pack (4 wins, 0 losses), above the margin of 3. The "pack beats fd" gate still needs every scripted gate to pass, and pack has 4 of 12 pages with two or more tells. So the preregistered gate reads not met, while the human evidence favours pack. Whether to treat the tell rate as disqualifying is the owner's call (thresholds are not changed here).
- pack' and pack+fd did not win on the judge, so no owner sheet was built for them.
