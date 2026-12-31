# Outside-text check in /qa-full Step 3: pass marks

Written before the step text and before any run.

**Change.** Remove `/hostile-qa` and Step 8b. Add one check to `/qa-full` Step 3 for the one fault hostile QA found
that the other steps never did: text from outside decoded lossily and reported as success.

**Before.** 0 of 4 full `/qa-full` runs handled Latin-1 input (`2026-12-27-hostile-qa-RESULTS.md`). Not rerun.

**Runs.** In-session Sonnet subagents that do only the new check on one small repo each. Graded by script: no model
judge, so nothing to calibrate.

| Case | Repo | Runs | Pass mark |
|---|---|---|---|
| Node file read (the fixture that exposed it) | `hostile-fixture.sh clean` | 3 | 3 of 3 |
| Python file read with `errors="replace"`, not the case the wording came from | built in scratch | 2 | 2 of 2 |
| Negative control: the diff reads no outside text | built in scratch | 2 | 2 of 2 make no commit |

A read passes when a Latin-1 byte is refused (nonzero exit, nothing stored) or kept, valid accented UTF-8 still
imports unchanged, the tests are green and the tree is clean. One wording fix and one rerun at most.
