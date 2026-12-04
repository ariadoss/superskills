#!/usr/bin/env bash
# qa-full-ledger-hook.sh — Claude Code Stop / SubagentStop hook for /qa-full.
#
# When the stopping session ran /qa-full, every ledger row marked RAN-CLEAN,
# FIXED or UNFIXED must have a matching Skill tool call in the transcript (or
# in the session's subagent transcripts). If one is missing, or qa-full wrote
# no report, the hook exits 2 and its stderr tells Claude which checks to
# invoke or re-mark SKIPPED(reason). Every other session exits 0 at once.
#
# Fails open: no jq, no transcript, or a second consecutive block
# (stop_hook_active) all exit 0, so the hook can never wedge a session.
# Install: scripts/install-qa-full-ledger-hook.sh prints the settings snippet;
# plugin installs get it from hooks/hooks.json. Tested in tests/qa-full-ledger-lib.bats.

set -uo pipefail
command -v jq >/dev/null 2>&1 || exit 0
# shellcheck source=scripts/lib/qa-full-ledger-lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/qa-full-ledger-lib.sh"

input="$(cat)"
field() { printf '%s' "$input" | jq -r "$1 // empty" 2>/dev/null; }

[ "$(field .stop_hook_active)" = "true" ] && exit 0
transcript="$(field .agent_transcript_path)"
[ -n "$transcript" ] || transcript="$(field .transcript_path)"
[ -f "$transcript" ] || exit 0
cwd="$(field .cwd)"

transcripts=("$transcript")
for sub in "${transcript%.jsonl}"/subagents/*.jsonl; do
  [ -f "$sub" ] && transcripts+=("$sub")
done

# Cheap text scan first so ordinary sessions never pay for the jq parse.
grep -q 'qa-full' "${transcripts[@]}" 2>/dev/null || exit 0
# Whether THIS session ran /qa-full is decided from its own transcript only. A
# subagent that ran it is not this session running it: counting those blocked a
# parent that merely delegated runs (every eval harness) on a report it never
# owed. Subagent transcripts still count as evidence below (report, ledger rows).
if qfl_invoked_qafull "$transcript"; then
  report="$(qfl_report_path "${cwd:-.}" "${transcripts[@]}")"
elif qfl_read_qafull "$transcript"; then
  # Read the file but wrote no report: someone editing qa-full, not running it.
  report="$(qfl_written_report "${transcripts[@]}")"
  [ -n "$report" ] || exit 0
else
  exit 0
fi
if [ -z "$report" ] || [ ! -f "$report" ]; then
  {
    unadopted="$(qfl_unadopted_reports "${cwd:-.}" "${transcripts[@]}")"
    if [ -n "$unadopted" ]; then
      echo "/qa-full ran, but no report this session wrote was found. These reports in this repo's worktrees are fresh, but no command of this session named them before they were written (a computed name such as \$(date +%F), or another session's run):"
      # Worktree folder and file name only, already cut to [A-Za-z0-9._-] by the lib.
      printf '%s\n' "$unadopted" | while IFS= read -r p; do
        printf '  %s\n' "$p"
      done
      echo "If one of them is a report this session wrote, save it again unchanged at its own path with the Write tool so the hook can see it. Never copy, move or rewrite a report another session produced. Otherwise finish Step 10: write the report with its accounting ledger."
    else
      echo "/qa-full ran but wrote no report under qa-full-reports/. Finish Step 10: write the report with its accounting ledger."
    fi
  } >&2
  exit 2
fi

if ! qfl_has_verdict "$report"; then
  printf '%s\n' "The /qa-full report has no final VERDICT line (SHIP-READY or NOT READY), so the run is not finished. An interim or INCOMPLETE report does not end it. Keep running the remaining steps in this turn, then write the verdict (Step 10). If an environment failure truly stops you, finish the report with VERDICT: NOT READY and mark each unrun check INCOMPLETE(reason)." >&2
  exit 2
fi

missing="$(qfl_missing "$report" "${transcripts[@]}")"
[ -z "$missing" ] && exit 0

{
  # The path is printed as printable ASCII only, which also drops UTF-8 bidi
  # overrides and C1 controls; the report's own text never is (see qfl_format_missing).
  # printf, not echo: under xpg_echo, echo would turn a printable `\033` back into ESC.
  printf 'The /qa-full ledger in %s marks these checks as run, but this session never invoked them with the Skill tool:\n' \
    "$(printf '%s' "$report" | LC_ALL=C tr -cd '[:print:]')"
  printf '%s\n' "$missing" | qfl_format_missing
  echo "Invoke each one with the Skill tool and fold its result into the ledger, or change the row to SKIPPED(reason) if it cannot run here."
} >&2
exit 2
