## Step 8: Design + accessibility pipeline — visual check, `/a11y`

**Visual check (when the diff includes UI changes, unless `CLAUDE.md` opts
out).** Open each changed screen in the browser (as in Step 7) at desktop and
phone width and take a before screenshot. Fix what looks wrong: visual
consistency, hierarchy, spacing, slow interactions, a generic AI look. Commit
each fix atomically, then take the after screenshots and cite both in the
ledger. Like Step 7, it counts as run only with browser calls against the running
app. Visual findings you can't fix are warnings, not blockers. If the project
opted out in `CLAUDE.md`, record SKIPPED("project opt-out") and move on.

**`/a11y` (when the UI change is heavy and likely to affect assistive tech —
new/changed interactive components, forms, ARIA/`role`/`tabindex`,
focus/keyboard handling, images, color/contrast, motion; see `/a11y`'s trigger
section).**
1. **Audit:** run the static pass on the diff, and the **dynamic axe pass** when
   the dev URL is reachable (it is, if Step 6/7 ran).
2. **Fix:** every CRITICAL/SERIOUS — native element over ARIA-on-a-div, missing
   label/name, unreachable-by-keyboard control, focus trap, contrast below
   ratio, missing reduced-motion guard. Commit atomically.
3. **Verify:** re-run the same pass; CRITICAL that survive ⇒ UNFIXED blocker.

Scope split: the visual check owns *visual* quality; `/a11y` owns WCAG /
assistive-tech correctness. They overlap on contrast — `/a11y`'s measured
contrast finding is authoritative.
