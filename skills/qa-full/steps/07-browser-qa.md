## Step 7: Browser test pipeline (auto-run if triggered)

> Test the app like a user would, fix what breaks, then try it again. This
> replaces manual click-through QA, and a human is present.

Trigger when the diff includes anything a human would manually QA in a browser:
UI/frontend code, pages/routes, forms, route handlers serving HTML, API
endpoints the UI consumes, auth/session flows, or config that changes
user-facing behavior. Server-rendered templates (Jinja, ERB, Blade, Twig,
plain `.html`) and static JS/CSS count as UI. Decide with the
`ui` trigger helper in `SKILL.md`, not by eye.

1. **Target.** Use the URL Step 4 or 6 resolved, else follow the
   target-resolution flow in `steps/00-config-and-dev-target.md`. A missing URL alone never justifies
   SKIPPED, stopping the pipeline, or declaring the browser test complete.
2. **Browser.** Invoke `/browse` and drive the running app with it. If it can't
   be invoked, use any browser tool the session has. Reading code is not
   running it.
3. **Audit:** use the pages and flows the diff affects like a user: the main
   path, wrong input, empty and error states, and the console errors. Keep a
   screenshot or console output for each flow. Record a bug only after you have
   seen it happen.
4. **Fix** each bug in the project's **QA tier** (`CLAUDE.md`, default
   `standard`: critical + high + medium; `quick`: critical + high;
   `exhaustive`: also low and cosmetic). Write the failing test first where a
   test can express the bug. One atomic commit per fix.
5. **Verify:** repeat the same steps in the browser and confirm each fix.
6. Fold the flows tested (each with its screenshot or console output), the fixed
   bugs (with commits) and any you could not fix into the ledger.

- User-facing CRITICAL/HIGH bugs you could not fix ⇒ UNFIXED blocker.
- No runnable app after the target-resolution flow, or no browser tool after
  trying its setup ⇒ SKIPPED(reason) and a NOT READY blocker. Say what setup was
  attempted and what the user needs to provide before the browser test can run.
