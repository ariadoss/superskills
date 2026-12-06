#!/usr/bin/env bash
# destructive-guard.sh: Claude Code hook (PreToolUse, Bash matcher). Asks the
# user to confirm (permissionDecision "ask", never a hard deny) before a Bash
# command that looks destructive: rm -rf outside /tmp and build dirs, git push
# --force/-f (not --force-with-lease), git reset --hard, git clean -f,
# git checkout -- ., DROP TABLE/DATABASE, kubectl delete, docker system prune.
# Anything else prints nothing and exits 0. The pattern list lives in
# scripts/lib/destructive-patterns.sh. The command is only matched as text,
# never executed, evaluated or expanded.
#
# Install (not done by this repo): add to ~/.claude/settings.json or a
# project's .claude/settings.json:
#   {"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[
#     {"type":"command","command":"/path/to/superskills/scripts/destructive-guard.sh"}]}]}}
#
# Any tooling failure (no jq, bad JSON) degrades to a silent allow.
set -u
input="$(cat 2>/dev/null || true)"
[ -n "$input" ] || exit 0
# shellcheck source=lib/destructive-patterns.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/destructive-patterns.sh"
# Cheap rejection before the jq fork: this hook sees every Bash tool call.
destructive_maybe "$input" || exit 0
command -v jq >/dev/null 2>&1 || exit 0

tool="$(printf '%s' "$input" | jq -r '.tool_name // empty' 2>/dev/null)" || exit 0
[ "$tool" = "Bash" ] || exit 0
cmd="$(printf '%s' "$input" | jq -r '.tool_input.command // empty' 2>/dev/null)" || exit 0
[ -n "$cmd" ] || exit 0

reason="$(destructive_reason "$cmd")" || exit 0
jq -n --arg r "destructive-guard: $reason. Confirm to run it." '{
  hookSpecificOutput: {
    hookEventName: "PreToolUse",
    permissionDecision: "ask",
    permissionDecisionReason: $r
  }
}'
