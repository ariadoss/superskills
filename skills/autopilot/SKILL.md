---
name: autopilot
description: |
  Take one feature from request to a branch that is ready to ship, by running the
  existing workflow in order without the user starting each step: /write-plan (which
  runs /plan-eng-review), /plan-design-review when there is UI,
  /team (independent tasks side by side), integration of any parallel branches,
  /qa-full once, then the /finish-branch choice. Use when asked to "autopilot this", "build this start
  to finish", or "plan it, build it and check it". It never pushes, merges or opens a PR
  by itself. Not for one small fix, brainstorming, or reviewing a plan without building
  it (/autoplan); use /write-plan when only a plan is wanted.
argument-hint: '<feature request, spec path, or plan path>'
triggers:
  - autopilot this
  - build this start to finish
  - plan it build it and check it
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
metadata:
  upstream: https://github.com/Yeachan-Heo/oh-my-claudecode
  credits: "Stage order, resume and stop rules adapted from its autopilot skill (MIT)"
---

# Autopilot

Autopilot only decides which skill runs next. In Claude Code, invoke each stage
with a foreground `Skill` call. In Codex or another host without that tool,
read the stage's installed `SKILL.md` and follow it in this session. A read
alone does not complete a stage; its own rules and verification still apply.

```
request → plan + eng review → design review (UI) → build → integrate → /qa-full → you choose
```

**Announce at start:** "Running autopilot: plan, build, QA, then you decide how it lands."

## Rules

- **Questions come first.** Everything the user must decide is settled in stages 1 and 2.
  From the start of stage 3 to the menu in stage 6, ask only when a stage is blocked.
- **Never push, merge to the main branch, open a PR or deploy** before the user picks it
  in stage 6. Never spend money without a yes.
- **Nobody there to answer?** Continue on the safest reversible choice and record it in
  the plan's Assumptions. If the choice is hard to reverse, leave that part out and say so.
- **Stop when stuck.** The same failure three times ends the run: report what failed, what
  was tried and what is needed.
- **Between stages, keep going.** One line of status, then invoke the next
  stage using the host-specific method above.

## Where to start

Start at the first stage whose result does not exist yet. This is also how to resume.

| Found | Start at |
|---|---|
| Vague request, or a clear one with no plan | 1 |
| Plan with an engineering review, UI in it, no design review | 2 |
| Plan reviewed, tasks not finished (check the ledger in `.superpowers/sdd/<plan>/` and `git log`) | 3 |
| All tasks finished, a listed lane not merged | 4 |
| Everything merged, no SHIP-READY report for the current HEAD | 5 |
| SHIP-READY report for the current HEAD | 6 |

A plan the user hands over that never had an engineering review gets `/plan-eng-review`
first.

## Stages

**1. Plan.** If the goal or the success check is missing, offer `/deep-interview` once.
Then invoke `/write-plan`. It runs `/plan-eng-review` itself, so do not run that again.
When it asks "Which approach?", or the plan's header names a skill to execute it
with, stage 3 decides instead: do not ask the user, and do not start building until
stage 2 is settled.

**2. Design review.** If the plan adds or changes anything a user sees, invoke
`/plan-design-review` and give the plan's path as the target, so it does not stop to ask
what to review. No UI: skip it and say so. Skill not installed (it comes with gstack):
skip it and say so in the final report. If it changed the plan's tasks or structure, run
`/plan-eng-review` once more on those changes.

**3. Build.** Work on a feature branch, never the main one (`/worktrees` if isolation is
needed). Invoke `/team` with the plan: it builds independent tasks side by side, and
hands a plan with none to `/subagent-driven-development`. Either one ends by pointing to
`finish-branch`: **do not do that yet**. Go to stage 4.

**4. Integrate.** List the lanes: every other branch or worktree building part of this
feature that must ship in the same PR, from the plan, the user and your own dispatches.
Ignore unrelated branches. No lanes: go on. For each lane, `git merge-base --is-ancestor
<lane> HEAD` says whether it is in.
- A lane is still being built: stop here. Report this branch as built and waiting, name
  the lane, and do not run `/qa-full`.
- This branch is itself a lane someone else will merge: the same stop.
- All lanes finished: merge the missing ones into this feature branch, resolve conflicts,
  and run the tests that cover the merged files.

**5. QA, once.** Invoke `/qa-full` on the integrated branch. This is its only run: not per
task and not per lane. Give it the answers the user already gave.
- **SHIP-READY:** go to stage 6.
- **NOT READY:** stop and report the blockers with what was tried. No finish menu. After
  the blockers are fixed, run `/qa-full` again.
- Any commit after the verdict makes it out of date: run it again before stage 6.

**6. Hand over.** Lead with the assumptions the user may want to reverse, then what was
built, the QA verdict and report path, and skipped stages with reasons. Then invoke
`/finish-branch` and let the user pick from its menu.
