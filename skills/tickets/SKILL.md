---
name: tickets
version: 1.0.0
description: |
  Run work through a markdown ticket board shared by every worktree of the
  repo: file tickets with checkable "Done when" lines, claim them by
  priority, work each in its own worktree, gate each on a fresh-context
  reviewer, and queue decisions for the human instead of stopping in chat.
  Use when asked to "file a ticket", "work the board", "what's waiting on
  me", "run the tickets", or when a long multi-task effort needs state that
  survives compaction. Runs only when invoked: never schedule it.
  Not for a single plan run end to end (use /subagent-driven-development).
argument-hint: '[file <title> | work [n] | human | status]'
allowed-tools:
  - Read
  - Glob
  - Grep
  - Bash
  - Write
  - Edit
  - Agent
  - Skill
---

# /tickets

The board is a directory of markdown files, one ticket each, shared by every
worktree of this repo and ignored by git. `$T` below is this skill's
`scripts/tickets`. Shell variables do not survive between commands, so set
`T="<this skill's dir>/scripts/tickets"` in each command that uses it, and run
it from inside the repo. `$T path` prints the board directory and `$T` alone
prints usage.

| Command | Does |
|---|---|
| `$T new '<title>' <P0-P3> <filed_by> [parent] [touches]` | files a `triage` ticket and prints its file path. The id is the file name without `.md` |
| `$T ls [state]` | id, state, priority and title, tab-separated, oldest first |
| `$T show <id>` | prints a ticket |
| `$T move <id> <state> <actor> ['<note>']` | changes state. `ready-for-human` and `done` need a note |
| `$T claim <actor> [id]` | takes the best ready ticket (or `<id>`), makes it `agent-working` and prints its id |
| `$T renew <id> <actor>` | extends the lease. Only the claim's actor can |
| `$T log <id> <actor> '<text>'` | appends one line to the ticket's `## Log` |
| `$T reap` | returns expired claims to `ready-for-agent` |
| `$T human` | what waits on a person, each with its latest log line |

Exit codes: 0 ok. 2 bad input or no such ticket. 3 refused by a board rule,
so read the message and do not retry the same command. 4 nothing claimable, or
the board is busy: after `board busy`, run the command again, three tries in
all. Then stop and report the lock, `.locks/.board` under `$T path`. Never
delete it unasked.

**Keep free text out of the shell's reach.** Put titles, notes and log text in
single quotes: inside double quotes, a backtick or `$(...)` runs as a command.
When the text has an apostrophe, pass it through a quoted heredoc variable:

```bash
read -r note <<'EOF'
Q: keep the customer's old id? Tried: `migrate.sh` drops it. Default: keep it
EOF
"$T" move <id> ready-for-human planner "$note"
```

States: `triage`, `ready-for-agent`, `agent-working`, `agent-review`,
`ready-for-human`, `done`. Only `claim` can start a ready ticket: `move`
refuses `ready-for-agent` to `agent-working`.

## Roles

You are the **controller**: the only one who changes ticket state. You run
every move, and the `<actor>` in it is the role the move is made for.
- **Planner:** you, filing tickets and promoting `triage` to `ready-for-agent`.
- **Worker:** a subagent per claimed ticket, each in its own worktree
  (Agent tool `isolation: "worktree"`, or `/worktrees`). Workers never touch
  the board and never talk to each other. They report back to you.
- **Reviewer:** a fresh subagent that did not write the code, given the
  ticket, the diff and the worker's list of changed tests, never the worker's
  reasoning.

Workers and reviewers hold the code to `ENGINEERING_STANDARDS.md` in the
superskills install.

## File a ticket

`$T new '<title>' <P0-P3> planner '' '<path> <path>'`, then edit the file it
prints: one outcome under `## Goal`; one to three `- [ ]` checks under
`## Done when`, each a command or observable result with its expected outcome;
a non-empty `## Out of scope`. `touches` lists the paths the work will change,
separated by spaces: literal paths only, no commas, `*` or `?`.

A check runs more than once (worker, reviewer, and again after a requeue), so
it must be safe to repeat. A step that cannot be undone (publish, deploy,
delete, spend, send) is never a check.

Promote with `$T move <id> ready-for-agent planner`. The board refuses a
ticket missing any of these. Promotion locks `Done when`: after an edit to it,
the ticket cannot pass review until it has gone through `ready-for-human` and
been promoted again.

## Work the board (`/tickets work [n]`, default n = 3)

1. `$T reap`, then `$T human`, `$T ls agent-working` and
   `$T ls agent-review`. If the human queue is non-empty, show it first in one
   short list. A claim is yours if this session made its worker name. Resume
   yours from the `branch <name> <sha>` in its log: renew it, then
   `agent-review` goes to step 5 and `agent-working` to a worker told to
   continue from that commit. Report every other claim and leave it alone.
2. A ready-to-merge ticket in `ready-for-human` is not on the default branch
   yet, and the board does not hold its paths. Compare its `touches` with the
   `ready-for-agent` tickets'. On overlap, leave that ticket waiting (claim the
   others by id), or have its worker branch from that PR's branch.
   Claim up to n tickets, one `$T claim <worker-name> [id]` each, with a new
   name per claim that no other session will use: `w1-<random>`.
   `nothing claimable` (exit 4) ends the claiming: a ticket whose `touches`
   overlap an active one waits until that one is finished. With nothing claimed
   or resumed, stop and report.
3. Before dispatching, read each claimed ticket's checks. If one would publish,
   deploy, delete or spend, dispatch nothing for it: escalate (below). The
   person does that step and rewrites the check to a read-only one, or closes
   the ticket, before it is requeued.
   For each other claim, `$T renew <id> <worker>`, then dispatch a worker in the
   background. The brief opens with: "Work only on the delegated task, use
   only the tools available to you, do not ask the user questions, and finish
   with a concise result." It then gives the full `$T show <id>` text and asks
   the worker to commit its work, run every `Done when` check, quote the
   output, and report its branch, commit and worktree path. It also says:
   never weaken, narrow or delete a test to make it pass; report the failing
   test instead, and list every existing test you changed. A worker that
   needs a decision the repo cannot answer reports the question instead of
   guessing. If the ticket's log already has a `branch <name> <sha>` line (its
   lease was reaped), the worker continues from that commit.
4. As each worker reports, `$T renew <id> <worker>` first. Exit 3 means the
   lease was reaped: say so and drop that result. Otherwise
   `$T log <id> <worker> 'branch <name> <sha>: <one-line summary>'`. A blocked
   worker's ticket goes to `ready-for-human` (below). Otherwise
   `$T move <id> agent-review <worker>`.
5. **Review gate:** `$T renew <id> <worker>`, then dispatch a reviewer in the
   worker's worktree, at the reported commit, with the ticket and any test
   changes the worker listed. It reviews
   read-only: `/basic-review`, or `/review` told to report findings and apply
   no fixes. It runs every `Done when` check itself in that worktree, quotes
   the output, and judges against those checks, not against taste. It also
   reads every changed test in the diff against `## Goal`: a weakened, narrowed
   or deleted test is a blocking defect even when all checks pass.
   - Pass: open a PR (never merge), then `$T move <id> ready-for-human
     reviewer 'PR <url> ready to merge; Done when re-run: <n>/<n> pass'`. With
     no remote, or no permission to push, name the branch instead of a PR.
   - Blocking defect inside this ticket's scope: `$T move <id> agent-working
     reviewer`, `$T renew <id> <worker>`, and send the findings to the same
     worker. Fixes go to the worker, never into the reviewer's hands. After
     two failed rounds, send it to `ready-for-human` with the findings.
   - Real defect **outside** this ticket's scope: `$T new '<title>' <P>
     review:<id> <id> '<paths>'`, with file:line evidence under `## Goal`.
     It stays in `triage`. The board takes three per reviewed ticket (exit 3
     after that): put the rest in your report.
6. Report: claimed, passed, sent back, escalated, filed to triage.

## Escalate to the human

Use `ready-for-human` only for a gap the repo cannot answer: an ambiguous
requirement, an irreversible or external action (spending money, deleting,
publishing, deploying), or a `Done when` check that cannot be run. Anything
answerable by reading the code is not an escalation. The note has all three
parts:

`$T move <id> ready-for-human <actor> 'Q: <the decision>. Tried: <what you checked>. Default: <what you would do>'`

It works from `triage`, `agent-working` and `agent-review`. From
`agent-review` with an edited or unstamped `Done when`, the board refuses it:
`$T move <id> agent-working <actor>` first, then escalate. `$T human` shows
only the latest log line, so do not `log` to that ticket afterwards. The human
answers by editing the ticket and running
`$T move <id> ready-for-agent human`, or closes it with
`$T move <id> done human '<why>'`.

## What the human sees

`/tickets human`: run `$T human`. `/tickets status`: run `$T ls` and group the
rows by state.

## Never

- Schedule this skill, add a hook or cron, or add a CI workflow for it.
- Merge a PR, or move a ticket to `done` on your own judgment.
- Edit `## Done when` on a promoted ticket. The board refuses it at review time.
- Promote a reviewer's ticket in the same run that filed it: it waits in
  `triage`.
