# /team: results against the pass marks in 2026-12-29-team-PREREG.md

All runs were in-session subagents (Sonnet; one final review ran on Opus). Small n: counts, not rates.

| Check | Pass mark | Result |
|---|---|---|
| Routing: the two parallel requests | 6 of 6 pick `team` | 6 of 6 |
| Routing: the other eight | 0 of 24 pick `team` | 0 of 24 |
| Routing: overall | at least 27 of 30 | 30 of 30 |
| End to end, 2 runs: tests, side-by-side dispatch, lanes removed, origin unchanged, clean tree | 5 of 5 in both | 5 of 5 in both |
| `/autopilot` reading, five situations, 3 runs | each right 3 of 3 | 3 of 3 each |

The `separate` case (five unrelated features, one pull request each) drew `captain` in every run, which counts
under the registered `none` rule and is the better answer.

**Changed after the runs.**

- `/autopilot`'s description and stage 1 still named `/subagent-driven-development` as the build step. The reading
  runs flagged it. Both now say `/team`, and routing was run again on the new description: 30 of 30, same picks.
- `/team` did not say how to package a lane's diff for review (the lead's `HEAD` does not move), to wait for the
  implementer's return before reviewing, or to give the reviewer the lane path. Both build agents raised the first
  point and worked around it. These sentences were added after the builds and have not been run.

**Which text each check ran on.** Routing and the two builds: `63e3ffd` (the routing rerun used the description later
committed in the results commit). The `/autopilot` reading in the table also ran on `63e3ffd`, before its stage 1 and
description changed.

**Second round, after a review of the above** (on `438da3a`, supplement, not registered in advance): `/team` now falls
back to `/subagent-driven-development` on any FAIL line, a plan with no `plan-graph` block included (before, it was
told both to stop and to fall back). `/autopilot` stage 1 now says stage 3 outranks the plan header's "use
subagent-driven-development" line. Three reading runs: `/autopilot` 5 of 5 in each, the fifth with that header and
`/write-plan`'s "Which approach?" question; `/team` fall-back 4 of 4 in each.

**Not shown.** The fall-back, a lane holding several tasks, a lead that is itself a linked worktree (script test only)
and finding the scripts from an installed copy (script test only) were never run by a building agent. Both parallel
routing cases echo the description's own trigger phrases, and no case covers "execute this plan" on independent tasks
with no parallel wording, where `/subagent-driven-development`'s description competes directly. Neither run had a merge conflict, a fix round, a failing gate or more than two lanes; the conflict
and refusal paths of `scripts/team-lane` are covered by `tests/team.bats` only. No timing comparison with building
one task at a time was made, so nothing here says `/team` is faster. Each run took about nine minutes.

**Noticed, not fixed (outside `/team`).** `task-brief` for a plan's last task also copies the "Test Plan &
Verification" section, because it stops only at the next task heading.
