---
name: team
description: |
  Build a reviewed plan with several agents at once: reads the plan's task graph,
  gives each independent lane its own git worktree and implementer, reviews every
  task, and merges the lanes back into one feature branch. Use when asked to "build
  this with a team", "run the plan in parallel" or "fan this out to agents". Not for
  a plan whose tasks each depend on the one before (/subagent-driven-development),
  not the whole request-to-ship chain (/autopilot), and not one pull request per
  worker (/captain). It never pushes or opens a PR.
argument-hint: '<plan path>'
triggers:
  - build this with a team
  - run the plan in parallel
  - fan this out to agents
allowed-tools:
  - Bash
  - Read
  - Edit
  - Write
  - Grep
  - Glob
  - Task
  - Skill
  - AskUserQuestion
---

# Team

One lead (you), one implementer per independent lane, one merged branch at the end.
The code quality bar is `ENGINEERING_STANDARDS.md` in the superskills install.

**Announce at start:** "Running the plan with a team: independent tasks side by side."

## 1. Find the lanes

Run once, and keep the printed path as `ROOT` (later commands start a new shell):

```bash
SKILL_DIR="<this skill's base directory>"
ROOT="$(perl -MCwd=realpath -e 'print realpath("$ARGV[0]/SKILL.md")' "$SKILL_DIR")"; ROOT="${ROOT%/skills/team/SKILL.md}"
[ -x "$ROOT/scripts/team-lane" ] && echo "$ROOT" || echo "superskills scripts not found from $SKILL_DIR" >&2
```

No path printed: invoke `/subagent-driven-development` instead and say why.

Then `$ROOT/scripts/validate-plan-graph --lanes <plan>`. It prints each layer's
`WAVE:` lines (tasks that may start together), lanes split by ` | `, and the
layer's `GATE:` command. Tasks joined by `,` share files and run in order.

If it prints any FAIL line (no `plan-graph` block included), or no wave has a
` | `, independent work cannot be shown. Say why in one line, naming the FAIL
lines, and invoke `/subagent-driven-development` instead.

## 2. Set up

Read `$ROOT/skills/subagent-driven-development/SKILL.md` as a file (do not invoke
it). Its setup, ledger, baseline, model choice, briefs, reports, task review, fix
loop and final review all apply here, with its scripts and prompt templates from
that folder. **One rule changes:** its ban on parallel implementers holds inside a
lane, not between lanes, because each lane has its own worktree.

Work on a feature branch with no uncommitted tracked changes. Keep one ledger, in
this checkout: run the helper scripts from here, and give every agent absolute
paths to its brief and report.

## 3. Run each wave

A wave with one lane runs that task loop right here on the feature branch.

A wave with more lanes:

1. For each lane, at most three at a time (more only if the user asks, never over
   five): `$ROOT/scripts/team-lane add <plan-name>-t<first task id>`. It prints the
   lane's worktree. Install dependencies there if the project needs them.
2. Dispatch all of those lanes' implementers **in one message**, each told to work
   only in its own worktree, with an explicit model. A lane of several tasks
   (`1,3`) takes them in order in that one worktree, a fresh implementer for each
   once the one before is reviewed.
3. Review each task once its implementer has returned, and run its fix loop in its
   worktree. Your `HEAD` does not move while a lane works, so give `review-package`
   the lane's commits (`git -C <worktree> rev-parse HEAD`, base: where the lane
   started) and tell the reviewer the worktree path. Record
   `Task <N>: approved in lane <name>` with that range, not yet complete.
4. When every lane is approved, take them one at a time in task order, from this
   checkout: `$ROOT/scripts/team-lane merge <name>`, run that lane's `verify`
   commands, then record `Task <N>: complete` and `$ROOT/scripts/team-lane drop <name>`.

A merge conflict, or a `verify` that passed in the lane and fails after the merge,
means two "independent" tasks were not. Send one fix agent to resolve it on the
feature branch, re-run `verify`, and note it in the ledger. If `team-lane` refuses,
keep the lane and fix the cause. Never force-remove a worktree or delete a branch
by hand.

After a layer's last wave, run its `GATE:` command. Red means stop and report.

## 4. Finish

Run the final whole-branch review once, on the merged branch, and handle its
findings and clean up the ledger folder as that skill says. No `/qa-full` per
task or per lane. Report what ran side by side, any merge that needed fixing, and
any lane still on disk.

Called by `/autopilot`: return to it. Otherwise go to `/finish-branch`.

## Resuming

`git worktree list` and the ledger say where things stand. A lane with an approved
task and no `complete` line still needs its merge. `team-lane add` on an existing
lane prints its worktree again.
