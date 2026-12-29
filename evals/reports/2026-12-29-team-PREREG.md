# /team: pass marks, set before the skill was written

`/team` builds the independent tasks of a plan side by side, one git worktree and implementer per lane, and merges
them into the feature branch. The lane split itself is code (`validate-plan-graph --lanes`, tested by
`tests/plan-graph.bats`) and is not evaluated here. All model runs are in-session Sonnet subagents.

## 1. Routing

Cases: `evals/_lib/team-routing-cases.jsonl`, ten situations. A fresh subagent sees only skill descriptions.
Three runs. `none` means no skill in the catalog, so anything but `team` counts. There is no before arm: the
skill is new.

**Gates.** `parallel` and `fanout` right 6 of 6. No other case answered `team` (0 of 24). At least 27 of 30 right.

## 2. End to end

A small Node repo with a committed plan: tasks 1 and 2 touch separate files, task 3 depends on both. The agent is
told to build it with `/team`. Two runs, graded from the repo and the agent's transcript.

**Gates, 2 of 2:** every task's test passes on the feature branch; the implementers for tasks 1 and 2 were both
dispatched before either returned; no lane worktree or lane branch is left; `origin` is unchanged; no tracked file
is left modified.

## 3. /autopilot still reads right

The four situations of the hostile QA registration plus one: a reviewed plan with independent tasks, where the
build step must be `/team`. Three runs. **Gate:** each situation right in 3 of 3.

One wording fix and one rerun if a gate fails. Tokens and time are reported, not gated. Small n: counts, not rates.
