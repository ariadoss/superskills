# Design pack, heuristics loop: protocol (written 2026-12-01, before any page below is built)

Why: `newI` shipped as 2.57.0 after loop 3 and `C3` (`2026-12-01-design-pack-judged-loop.md`). The owner then read every task unblinded and asked for up to three more loops that add usability and landing-page heuristics to the wording, with Bret Victor's "Magic Ink" ranked above them, aimed at the tasks `new` lost or tied. The new pages are judged against our own `newI` pages and against `imp`.

## Sources folded into the wording, in priority order

1. Bret Victor, "Magic Ink: Information Software and the Graphical Interface" (the owner's PDF, every page read).
2. Don Norman, *The Design of Everyday Things*: affordances, signifiers, mapping, feedback, constraints, conceptual model, slips and mistakes.
3. Jakob Nielsen's ten usability heuristics.
4. "How do you write an enticing homepage?" (the owner's paste): purchase rate is desire minus labor and confusion; a descriptive header plus a hook; a subheader that explains how; social proof; features paired with objections; one unmissable action, repeated.

Where they conflict, the earlier source wins, and the existing honesty rule (never invent logos, testimonials, awards or measured results) wins over all four. Conflicts are listed in the report.

The owner's comments on `C3` and loop 3 are added too: fit to the subject beats looking more designed; the main button is big and unmissable; a picture of the brand's namesake whose parts carry the product's real information (`imp` B41's kestrel, with each field mark labelled by one of the tool's commands) is an idea worth trying.

## Tasks (a tuning set: all were seen before)

- **Target, seven** (where `new` lost, tied, or had the smaller button): B41, B48, B49, B50, B52, F17, F21.
- **Guard, three** (wins to protect, one of each kind): B42 hospice (grave), B54 solicitor (a form with one action), F19 library hours (an information page).

Briefs and prompts as in loop 3 and `C3`, word for word, except that the skill paths point at the new wording.

## Arms per task

- `J`: the new wording, built fresh by one Sonnet subagent (the same skills per task type as before).
- `I`: the existing `newI` page from loop 3 or `C3`, not rebuilt.
- `imp`: the existing impeccable page from `C2` or `C3`, not rebuilt.

Two Sonnet judges per task with shuffled letters (seeds 909 and 919). The rubric is loop 3's, with three lines added from the owner's comments on `C3` (fit beats finish, button size, a picture that carries information) and "they" for the reader. The added lines apply to all three arms alike.

## Thresholds, fixed now

A wording passes a loop when all of these hold:

1. **Gates on `J`:** overflow 0, hidden 0, edge 0, headline ≤1, figure ≤2, the phone check prints 0 problems on all ten, no display face on more than two pages.
2. **Better than our own:** both judges rank `J` above `I` on at least 6 of 10 tasks, and both rank `I` above `J` on at most 2.
3. **Better than impeccable on the targets:** both judges rank `J` above `imp` on at least 5 of the 7 target tasks.
4. **No harm to the guards:** on none of B42, B54 or F19 do both judges rank `J` last.

"Ranked above" reads the judge's best, second and worst order. A pair counts only when both judges agree.

## Loops and stopping

At most three wordings: `newJ`, then `newK`, then `newL`. Each loop rebuilds `J` on all ten tasks. Between loops the wording may change only in response to what the judges and the measurements said about the last loop, and each change is written into the report before the next build. The first wording that passes stops the run. If none passes, `newI` stays as shipped and the report says so.

A pass is tuning evidence on seen tasks, not a fresh test. Before anything new ships: the owner's blind pick between `J` and `I` pages, and the owner decides whether a fresh confirmation set is run.

Operational rules as before: Sonnet only, at most ten subagents at once, a builder the usage limit cuts off is resumed once with "continue", a page counts only when its builder hands back "done", and nothing is committed or shipped without the owner's yes.
