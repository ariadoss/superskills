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

**Not shown.** Neither run had a merge conflict, a fix round, a failing gate or more than two lanes; the conflict
and refusal paths of `scripts/team-lane` are covered by `tests/team.bats` only. No timing comparison with building
one task at a time was made, so nothing here says `/team` is faster. Each run took about nine minutes.

**Noticed, not fixed (outside `/team`).** `task-brief` for a plan's last task also copies the "Test Plan &
Verification" section, because it stops only at the next task heading.
