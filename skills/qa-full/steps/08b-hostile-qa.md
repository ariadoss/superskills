## Step 8b: Hostile QA pipeline — `/hostile-qa` (auto-run if triggered)

Trigger: the diff changes what a program does when it runs: a command, script, job,
handler, importer, client, parser, or anything that writes state, waits on something or
calls another service. Docs, comments, styling, and tests with no program change ⇒
NOT-TRIGGERED, naming what the diff does contain.

1. **Audit:** invoke `/hostile-qa` on the branch diff. It writes a scenario matrix to
   `qa-full-reports/hostile-<branch>.md` and runs every row.
2. **Fix:** each HIGH row, with a regression test that replays the scenario, one atomic
   commit per cause (`fix(hostile-qa): <scenario>`). Two rounds at most. The new tests
   are counted by Step 9, which is why this step comes first.
3. **Verify:** rerun the failed rows and the rows that share the changed code, then the
   related tests (Step 2).

Do not repeat what another step covers: live web endpoints belong to `/fuzz`, exploit
hunting to `/pentest` (Step 4), browser flows to Step 7. Step 2's one-retry rule still
applies to the existing suite. Three runs apply only to tests this branch added or changed.

**Ledger row:** RAN-CLEAN (every row PASS or N/A), FIXED(n), or UNFIXED (a HIGH row still
fails). A HIGH that survives is a blocker. An INCONCLUSIVE row is a warning that names
what could not be proved. If the program cannot be run here at all ⇒ SKIPPED(reason).
