---
name: executing-plans
description: Use when you have a written implementation plan to execute in a separate session with review checkpoints
metadata:
  upstream: https://github.com/obra/superpowers
---

# Executing Plans

## Overview

Load plan, review critically, execute all tasks, report when complete.

**Announce at start:** "I'm using the executing-plans skill to implement this plan."

**Note:** This works much better with access to subagents (Claude Code's `Agent` tool qualifies). If subagents are available, use `subagent-driven-development` instead of this skill.

## The Process

### Step 1: Load and Review Plan
1. Ensure an isolated workspace: use `worktrees` to create one or verify the existing one
2. Read plan file
3. Review critically - identify any questions or concerns about the plan
4. If the plan carries a `plan-graph` block, run `scripts/validate-plan-graph <plan file>`. A FAIL is a critical gap — raise it with your human partner before starting (one-shot: record the FAIL lines and stop). A plan without the block runs as before.
5. If concerns: Raise them with your human partner before starting
6. If no concerns: Create todos for the plan items and proceed

### Step 2: Execute Tasks

For each task:
1. Mark as in_progress
2. Follow each step exactly (plan has bite-sized steps)
3. Run verifications as specified
4. Mark as completed

**Layer gates:** the graph block declares one `GATE-EXIT` command per layer. Before the first task of every layer after the first, run the previous layer's GATE-EXIT. Red gate → STOP: report the failing output and do not start the layer (one-shot: write `GATE-FAILED.md` at the repo root with the failing output and stop). A green gate is recorded in one line before the next layer starts.

**Capability-grain tasks:** a task whose block `TASK <id>` line says `grain: capability` (grep the block by id) is expanded before execution: compose the full bite-sized steps (failing test with code, commands with expected output, implementation) from the task's contract line, the plan's interfaces, and the code as it now exists — the write-plan No Placeholders bar. If the contract turns out wrong against the real code, that is a plan defect: stop and report it; never silently improvise scope.

### Step 3: Complete Development

After all tasks complete and verified:

Before calling `finish-branch`, walk the plan's acceptance-criteria table row by row: run each row's command (or cite the test's passing run) and report per row: verified / not verified. A criterion with no green evidence is reported as not verified — never assumed.

- Announce: "I'm using the finish-branch skill to complete this work."
- **REQUIRED SUB-SKILL:** Use `finish-branch`
- Follow that skill to verify tests, present options, execute choice

## When to Stop and Ask for Help

**STOP executing immediately when:**
- Hit a blocker (missing dependency, test fails, instruction unclear)
- Plan has critical gaps preventing starting
- You don't understand an instruction
- Verification fails repeatedly
- A layer's GATE-EXIT fails

**Ask for clarification rather than guessing.**

## When to Revisit Earlier Steps

**Return to Review (Step 1) when:**
- Partner updates the plan based on your feedback
- Fundamental approach needs rethinking

**Don't force through blockers** - stop and ask.

## Remember
- Review plan critically first
- Follow plan steps exactly
- Don't skip verifications
- Reference skills when plan says to
- Stop when blocked, don't guess
- Never start implementation on main/master branch without explicit user consent
