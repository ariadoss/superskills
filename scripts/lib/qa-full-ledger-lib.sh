#!/usr/bin/env bash
# qa-full-ledger-lib.sh — checks a /qa-full accounting ledger against what the
# session actually invoked.
#
# /qa-full's ledger marks each check RAN-CLEAN, FIXED(n), UNFIXED, SKIPPED(...),
# NOT-TRIGGERED or MANDATORY-FAIL. A row that says the check ran is only true if
# the session loaded that sub-skill with the Skill tool; reconstructing a
# check by hand is not running it. These functions read Claude Code JSONL
# transcripts and the report markdown and list the rows with no matching call.
#
# Used by scripts/qa-full-ledger-hook.sh (Stop/SubagentStop hook) and by the
# qa-full eval grader. Requires jq; callers fail open when it is missing.
# Unit-tested in tests/qa-full-ledger-lib.bats.

# _qfl_tool_uses <transcript...> — one compact JSON object per tool_use block.
# Always succeeds: a malformed transcript (a subagent killed mid-write) yields
# every record but its bad lines (jq -R 'fromjson?' skips them). Returning the
# last jq's status instead made every caller's pipeline fail under the hook's pipefail whenever the LAST
# transcript was truncated, so the hook silently skipped the whole check.
_qfl_tool_uses() {
  local f
  for f in "$@"; do
    [ -f "$f" ] || continue
    jq -Rc 'fromjson? | select(type=="object" and .type=="assistant") | .message.content[]? | select(.type=="tool_use")' "$f" 2>/dev/null
  done
  return 0
}

# qfl_invoked_skills <transcript...> — skill names loaded via the Skill tool,
# plugin prefix ("superskills:") stripped, sorted and unique.
qfl_invoked_skills() {
  _qfl_tool_uses "$@" | jq -r 'select(.name=="Skill") | .input.skill // empty' | sed 's/^.*://' | LC_ALL=C sort -u
}

# qfl_invoked_qafull <transcript...> — exit 0 when the session invoked /qa-full
# through the Skill tool or as a typed slash command.
qfl_invoked_qafull() {
  # Pipe into `grep >/dev/null`, never `producer | grep -q`: grep -q exits
  # at the first match, the producer dies of SIGPIPE if it still has output, and
  # under the hook's pipefail that turns the match into a miss.
  qfl_invoked_skills "$@" | grep -x 'qa-full' >/dev/null && return 0
  local f
  for f in "$@"; do
    [ -f "$f" ] || continue
    jq -r 'select(.type=="user") | .message.content | if type=="string" then . else (map(.text? // "") | join(" ")) end' "$f" 2>/dev/null \
      | grep '<command-name>/qa-full</command-name>' >/dev/null && return 0
  done
  return 1
}

# qfl_read_qafull <transcript...> — exit 0 when the session read qa-full's
# SKILL.md directly (either following it by hand or just editing it).
qfl_read_qafull() {
  _qfl_tool_uses "$@" | jq -r 'select(.name=="Read") | .input.file_path // empty' \
    | grep '/qa-full/\(SKILL\.md\|steps/[^/]*\.md\)$' >/dev/null
}

# qfl_ran_qafull <transcript...> — invoked it, or read its SKILL.md.
qfl_ran_qafull() {
  qfl_invoked_qafull "$@" || qfl_read_qafull "$@"
}

# qfl_has_verdict <report.md> — exit 0 when the report carries a final verdict
# line naming exactly one of SHIP-READY or NOT READY. An interim report (or the
# unfilled "SHIP-READY | NOT READY" template line) is not a finished run.
qfl_has_verdict() {
  grep -E '^#+[[:space:]]*VERDICT:' "$1" 2>/dev/null \
    | grep -E 'SHIP-READY|NOT READY' >/dev/null || return 1
  ! grep -E '^#+[[:space:]]*VERDICT:' "$1" | grep 'SHIP-READY' | grep 'NOT READY' >/dev/null
}

# qfl_ran_rows <report.md> — for each ledger row whose status says the check
# ran (RAN-CLEAN, FIXED, UNFIXED), the /skill names in its first cell,
# space-separated. Rows that name no skill (Tests & build, Final pass) are skipped.
qfl_ran_rows() {
  awk -F'|' '
    NF >= 4 {
      status = $3; gsub(/^[ \t]+|[ \t]+$/, "", status)
      if (status !~ /^(RAN-CLEAN|FIXED|UNFIXED)/) next
      # Steps 7 and 8 drive the browser themselves: a browser call is their
      # evidence, not a skill (qfl_missing). Matched before /names, so a row
      # reworded to mention /browse cannot pass on the Skill call alone.
      row = tolower($2); gsub(/[*`]/, "", row); gsub(/^[ \t]+|[ \t]+$/, "", row)
      if (row ~ /^browser test([^a-z]|$)/) { print "browser:L" NR; next }
      if (row ~ /^visual check([^a-z]|$)/) { print "visual:L" NR; next }
      cell = $2; names = ""
      while (match(cell, /\/[a-z0-9][a-z0-9-]*/)) {
        names = names (names == "" ? "" : " ") substr(cell, RSTART + 1, RLENGTH - 1)
        cell = substr(cell, RSTART + RLENGTH)
      }
      if (names != "") { print names; next }
      # A RAN row with no /skill name used to be dropped here, so a reformatted
      # cell ("Review Step 3") claiming RAN-CLEAN escaped the check entirely.
      # Only the rows the qa-full template makes skill-less by design are exempt.
      label = $2; gsub(/^[ \t]+|[ \t]+$/, "", label)
      # Exact template labels only: a prefix match let "Final pass review step 3"
      # claim RAN-CLEAN unchecked.
      if (tolower(label) ~ /^(tests & build|final pass)( \(step (2|10)\))?$/) next
      # Emit ONE token outside the skill-name alphabet ([a-z0-9-]), so it can
      # never word-split into, or match, an invoked skill such as "review". It
      # names the row by LINE, never by its text: the hook relays this to the
      # agent as feedback, and report text may come from a repository the
      # session did not write (/cso 575717a8, prompt injection).
      print "unnamed:L" NR
    }' "$1"
}

# qfl_used_browser <any|picture> <transcript...>: exit 0 when the session made a
# call that tests a page (any), or yields a picture of one (picture). Tool calls,
# a browser_batch's actions included: screenshot, computer, console read, click,
# fill, type and other interactions. Bash: Aside, gstack's $B with a verb that
# drives or reads the page, or a Playwright/Puppeteer driver visible in the
# command. Loading /browse, probing for a browser, navigating, tracing and MCP
# snapshots (/web-perf takes one) do not count.
qfl_used_browser() {
  local need="$1"; shift
  _qfl_tool_uses "$@" | jq -r --arg need "$need" '
    # Command position: start, a new line or a separator, then any wrapper words.
    def cmd: "(^|[\\n;&|(])[ \\t]*((then|do|time|exec|\\{|uv run|timeout [0-9.]+[smhd]?|[A-Za-z_][A-Za-z0-9_]*=[^ \\t\\n]*)[ \\t]+)*";
    def path: "\"?([^ \\t\\n\"\u0027;&|]*/)?";
    def b: "(\"?\\$\\{?B\\}?\"?|" + path + "browse/dist/browse\"?)[ \\t]+";
    def pictures: "(screenshot|prettyscreenshot|responsive|snapshot([ \\t]+[^ \\t\\n;&|]+)*[ \\t]+-[a-z]*a)\\b";
    # The /browse commands that drive or read a page, not the ones that set up,
    # export or manage the browser.
    def verbs: ["goto", "back", "forward", "reload", "load-html", "newtab", "frame", "tab-each",
      "click", "dialog-accept", "dialog-dismiss", "device", "fill", "hover", "pinch", "press",
      "scroll", "select", "swipe", "tap", "touch", "type", "upload", "viewport", "wait",
      "accessibility", "data", "forms", "html", "links", "media", "text", "snapshot",
      "attrs", "cdp", "console", "css", "dialog", "eval", "inspect", "is", "js", "network",
      "perf", "storage", "ux-audit", "diff", "pdf", "chain", "run-code"];
    def reads: "(" + (verbs | join("|")) + ")(?![A-Za-z0-9_-])";
    # A chain gets its commands as JSON, so a picture verb is a quoted first item.
    def chain_picture:
      test(cmd + b + "chain\\b")
      and (test("\\[\\s*\\\\?\"(screenshot|prettyscreenshot|responsive)\\\\?\"")
           or test("\\[\\s*\\\\?\"snapshot\\\\?\"[^\\]]*\"-[a-z]*a\\\\?\""));
    def bash_picture:
      test(cmd + b + pictures)
      or chain_picture
      or ((test(cmd + path + "gstack-aside-repl\\b") or test(cmd + path + "aside\"?[ \\t]+(repl|exec)\\b"))
          and test("screenshot"; "i"))
      or test(cmd + "((npx|bunx|yarn|pnpm( exec| dlx)?)([ \\t]+(-y|--yes))?[ \\t]+)?" + path
              + "playwright(@[^ \\t\\n]+)?[ \\t]+screenshot\\b")
      or (test(cmd + path + "(node|python3?|bun|deno)\\b[^\\n]*( -e| -c| -p|<<| - )")
          and test("playwright|puppeteer") and test("\\.screenshot\\("));
    def bash_any:
      bash_picture
      or test(cmd + b + reads)
      or test(cmd + path + "gstack-aside-repl\\b")
      or test(cmd + path + "aside\"?[ \\t]+(repl|exec)\\b")
      or (test(cmd + path + "(node|python3?|bun|deno)\\b[^\\n]*( -e| -c| -p|<<| - )")
          and test("playwright|puppeteer") and test("\\.goto\\("));
    def tool_picture:
      (test("(^|__)computer$"))
      or (test("browser|chrome|playwright|devtools|puppeteer|preview_|computer"; "i") and test("screenshot"; "i"));
    # Exact names, server and browser_/puppeteer_/preview_ prefix stripped, so
    # select_page and select_browser are not "select".
    def tests_page: sub("^.*__"; "") | sub("^(browser|puppeteer|preview)_"; "")
      | IN("console_messages", "console_logs", "list_console_messages", "get_console_message",
           "read_console_messages", "click", "fill", "fill_form", "form_input", "type", "type_text",
           "press_key", "hover", "drag", "select", "select_option", "upload_file", "file_upload",
           "upload_image", "handle_dialog");
    def tool_any:
      tool_picture
      or (test("browser|chrome|playwright|devtools|puppeteer|preview_"; "i") and tests_page);
    # A browser_batch is the calls inside it.
    def calls:
      if .name | test("(^|__)browser_batch$") then
        (.name | sub("browser_batch$"; "")) as $server
        | .input.actions? | arrays | .[] | objects | select(.name | type == "string")
        | {name: ($server + .name), input}
      else . end;
    calls
    | select(
      if .name == "Bash" then
        (.input.command // "") | if $need == "picture" then bash_picture else bash_any end
      else
        .name | if $need == "picture" then tool_picture else tool_any end
      end
    ) | .name' | grep . >/dev/null
}

# qfl_format_missing — reads qfl_missing output on stdin, prints one bullet per
# row for the hook's message: "/a or /b" for a row naming skills, and the line
# number for an unnamed row, so it never reads like a slash command to invoke.
qfl_format_missing() {
  local row
  while IFS= read -r row; do
    [ -n "$row" ] || continue
    case "$row" in
      browser:L*) printf '  - the row on line %s claims a browser test ran but this session made no browser call that tests the page\n' "${row#browser:L}" ;;
      visual:L*) printf '  - the row on line %s claims a visual check ran but this session took no screenshot\n' "${row#visual:L}" ;;
      unnamed:L*) printf '  - the row on line %s claims a check ran but names no /skill\n' "${row#unnamed:L}" ;;
      *) printf '  - /%s\n' "${row// / or /}" ;;
    esac
  done
}

# qfl_missing <report.md> <transcript...> — ledger rows claimed as run where no
# named skill was invoked (or, for a browser row, no browser call was made);
# prints each such row's names.
qfl_missing() {
  local report="$1"; shift
  local invoked row name hit
  invoked="$(qfl_invoked_skills "$@")"
  while IFS= read -r row; do
    [ -n "$row" ] || continue
    hit=""
    case "$row" in
      browser:L*) qfl_used_browser any "$@" && hit=1 ;;
      visual:L*) qfl_used_browser picture "$@" && hit=1 ;;
    esac
    for name in $row; do
      printf '%s\n' "$invoked" | grep -x -- "$name" >/dev/null && { hit=1; break; }
    done
    [ -n "$hit" ] || printf '%s\n' "$row"
  done < <(qfl_ran_rows "$report")
}

# _qfl_mtime <file> — modification time in epoch seconds, or nothing.
# GNU stat reads BSD's `-f %m FILE` as --file-system and prints multi-line
# filesystem info before failing, so each attempt is captured separately and
# printed only on its own success; one can never leak into the other's output.
_qfl_mtime() {
  local m
  m="$(stat -c %Y "$1" 2>/dev/null)" && [ -n "$m" ] && { printf '%s\n' "$m"; return 0; }
  m="$(stat -f %m "$1" 2>/dev/null)" && [ -n "$m" ] && { printf '%s\n' "$m"; return 0; }
  return 1
}

# A jq definition: an ISO-8601 record timestamp as epoch seconds, or nothing.
# jq's fromdateiso8601 rejects fractional seconds and a +00:00 offset, so both
# are normalized first.
_QFL_JQ_EPOCH='def epoch: sub("[+-]00:?00$"; "Z") | sub("\\.[0-9]+Z$"; "Z") | try fromdateiso8601 catch empty;'

# qfl_session_start <transcript...> — the earliest record timestamp across the
# transcripts, as epoch seconds; nothing when no record carries one.
qfl_session_start() {
  local f
  # One jq PER transcript, deliberately. A single jq over all of them aborts the
  # whole stream at the first malformed line (a session killed mid-write), which
  # blanked this floor and silently disabled the stale-report check. Per file, a
  # truncated line costs only that file's later records. This runs once, at
  # session stop, so the extra forks are not on any hot path.
  for f in "$@"; do
    [ -f "$f" ] || continue
    jq -r 'select(type=="object") | .timestamp // empty' "$f" 2>/dev/null
  done | jq -Rr "$_QFL_JQ_EPOCH epoch" 2>/dev/null | LC_ALL=C sort -n | head -1
}

# qfl_latest_report <project-dir> [min-epoch] — newest qa-full-reports/*.md, or
# nothing. With min-epoch, a report last modified before it is not a candidate:
# the session cannot have written it.
qfl_latest_report() {
  local dir="$1" min="${2:-}" f m
  # Read line-wise: `for f in $(ls ...)` would word-split the project path itself.
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    if [ -n "$min" ]; then
      m="$(_qfl_mtime "$f")"
      # Unreadable mtime (file vanished mid-scan) is not evidence of freshness.
      [ -n "$m" ] || continue
      [ "$m" -lt "$min" ] && continue
    fi
    printf '%s\n' "$f"
    return 0
  done < <(ls -t "$dir"/qa-full-reports/*.md 2>/dev/null)
}

# qfl_written_report [--since <epoch>] <transcript...> — the last qa-full
# report the session wrote with Write or Edit that still exists, or nothing. A
# report since deleted (a subagent's eval fixture in a cleaned-up temp dir) must
# not hide a real one. With --since, a write stamped before that epoch does not
# count: in a resumed session it is the earlier /qa-full run's report. A write
# without a timestamp always counts. Lines that are not JSON are skipped, so a
# corrupt record does not hide the writes after it.
qfl_written_report() {
  local f t last="" since=0
  if [ "${1:-}" = --since ]; then since="${2:-}"; shift 2; fi
  case "$since" in "" | *[!0-9]*) since=0 ;; esac
  while IFS= read -r f; do
    [ -f "$f" ] && last="$f"
  done < <(for t in "$@"; do
             [ -f "$t" ] || continue
             jq -Rr --argjson s "$since" "$_QFL_JQ_EPOCH"' fromjson? | select(type=="object" and .type=="assistant")
               | select(([(.timestamp // "") | epoch] | first // 0) as $e | $e == 0 or $e >= $s)
               | .message.content[]? | select(.type=="tool_use" and (.name=="Write" or .name=="Edit"))
               | .input.file_path // empty' "$t" 2>/dev/null
           done | grep '/qa-full-reports/[^/]*\.md$')
  [ -n "$last" ] && printf '%s\n' "$last"
  return 0
}

# qfl_run_start <transcript> [transcript...] — when this /qa-full run began:
# the latest qa-full invocation (Skill call or typed /qa-full) in the first
# transcript, as epoch seconds. Falls back to qfl_session_start over all of
# them. A resumed session that runs /qa-full again must not accept the earlier
# run's report, and the session's first record can be days older than the run.
# Lines that are not JSON are skipped, so a corrupt record in the middle does
# not hide a later invocation.
qfl_run_start() {
  local t
  t="$(jq -Rr 'fromjson? | select(type=="object")
      | select((.type=="assistant" and any(.message.content[]?; .type=="tool_use" and .name=="Skill" and ((.input.skill // "") | sub("^.*:"; "")) == "qa-full"))
            or (.type=="user" and ((.message.content | if type=="string" then . else (map(.text? // "") | join(" ")) end) | contains("<command-name>/qa-full</command-name>"))))
      | .timestamp // empty' "$1" 2>/dev/null \
    | jq -Rr "$_QFL_JQ_EPOCH epoch" 2>/dev/null | LC_ALL=C sort -n | tail -1)"
  if [ -n "$t" ]; then printf '%s\n' "$t"; return 0; fi
  qfl_session_start "$@"
}

# qfl_report_path <cwd> <transcript...> — the last report this run wrote
# (qa-full may run against a repo other than the session cwd), else the newest
# report under the cwd that is no older than this run.
#
# The fallback exists because a report written by a Bash heredoc is invisible to
# qfl_written_report. It used to accept ANY report under the cwd, so a session
# that ran /qa-full against another repo (an eval fixture, a sibling project)
# was sent back to justify a days-old ledger it never wrote. A report is now
# rejected only when the transcript's own timestamps prove it predates the
# run (qfl_run_start); a transcript without timestamps keeps the old behaviour.
#
# Next comes a fresh report that one of this session's own commands named, in
# any worktree of the cwd's repo, the cwd included (see qfl_worktree_report).
# Only then the newest fresh report under the cwd that nothing named: a
# parallel session writing its own report into the shared main checkout used
# to win here over the report this session wrote in its worktree. With no
# start time there is no freshness floor, so the named search is skipped.
qfl_report_path() {
  local cwd="$1"; shift
  local written start found
  start="$(qfl_run_start "$@")"
  written="$(qfl_written_report --since "$start" "$@")"
  if [ -n "$written" ]; then printf '%s\n' "$written"; return 0; fi
  if [ -n "$start" ]; then
    found="$(qfl_worktree_report "$cwd" "$start" "$@")"
    if [ -n "$found" ]; then printf '%s\n' "$found"; return 0; fi
  fi
  qfl_latest_report "$cwd" "$start"
}

# _qfl_fresh_worktree_reports <cwd> <min-epoch> — fills _QFL_RM (mtimes) and
# _QFL_RF (paths) with every qa-full report, across the git worktrees of the
# cwd's repo, last modified at or after min-epoch. Arrays, not a joined string:
# a path may hold spaces, tabs or newlines. `worktree list -z` prints such a
# path whole; without -z a newline in it splits the record. Index i of one array
# matches index i of the other; callers read them right after the call. git
# before 2.36 has no -z, so the plain porcelain is read then instead, where a
# newline in a worktree path still splits it.
_qfl_fresh_worktree_reports() {
  local cwd="$1" min="$2" rec wt f m
  _QFL_RM=(); _QFL_RF=()
  while IFS= read -r -d '' rec; do
    case "$rec" in "worktree "*) wt="${rec#worktree }" ;; *) continue ;; esac
    for f in "$wt"/qa-full-reports/*.md; do
      [ -f "$f" ] || continue
      m="$(_qfl_mtime "$f")" || continue
      [ "$m" -ge "$min" ] || continue
      _QFL_RM+=("$m"); _QFL_RF+=("$f")
    done
  done < <(git -C "$cwd" worktree list --porcelain -z 2>/dev/null \
           || git -C "$cwd" worktree list --porcelain 2>/dev/null | tr '\n' '\0')
}

# _qfl_bash_lines <transcript...> — every line of every Bash command, as
# "<epoch><TAB><line>". The epoch is the record's timestamp, 0 when it has none.
_qfl_bash_lines() {
  local f
  for f in "$@"; do
    [ -f "$f" ] || continue
    jq -Rr "$_QFL_JQ_EPOCH"' fromjson? | select(type=="object" and .type=="assistant")
      | ([(.timestamp // "") | epoch] | first // 0) as $e
      | .message.content[]? | select(.type=="tool_use" and .name=="Bash")
      | (.input.command // "") | split("\n")[] | "\($e)\t\(.)"' "$f" 2>/dev/null
  done
  return 0
}

# qfl_worktree_report <cwd> <min-epoch> <transcript...> — the newest fresh
# report across the git worktrees of the cwd's repo whose file name one of this
# session's own Bash commands names as qa-full-reports/<name> no later than the
# file was last written, or nothing. A session started in the main checkout
# often runs /qa-full in a sibling worktree to keep the owner's local changes
# untouched, and a heredoc report there is otherwise never seen.
#
# Matching the report's name, not the worktree's path, means no path is
# resolved: a worktree reached through a symlink, a relative cd or ~ is found
# the same way. A parallel session's report is never adopted just because this
# session ran `git -C <repo> log` or a read-only cd there, and two worktrees
# cannot share a branch, so their <branch>-<date>.md names differ. A command
# that names the report only after it was written (`cat` of a parallel
# session's report) does not count: the file changed after the command, or the
# command did not write it. Commands without a timestamp count at any time.
# Tool output and file contents are not searched. Known miss: a name the shell
# computes (`$(date +%F)`); the hook then lists the fresh unnamed reports.
qfl_worktree_report() {
  local cwd="$1" min="$2" lines f m b re i best="" best_m=-1
  shift 2
  # Freshness first: most sessions have no fresh report in any worktree, and
  # then the transcripts are never parsed.
  _qfl_fresh_worktree_reports "$cwd" "$min"
  [ "${#_QFL_RF[@]}" -gt 0 ] || return 0
  lines="$(_qfl_bash_lines "$@")"
  [ -n "$lines" ] || return 0
  for ((i = 0; i < ${#_QFL_RF[@]}; i++)); do
    f="${_QFL_RF[$i]}"; m="${_QFL_RM[$i]}"; b="${f##*/}"
    # A newline in the name would split the pattern into two.
    case "$b" in *$'\n'*) continue ;; esac
    # The name must end there: writing x.md.bak or x.mdx does not name x.md.
    re="$(printf '%s' "$b" | sed 's/[][\\.*^$+?(){}|/]/\\&/g')"
    # Two seconds of slack: mtime and the record's timestamp are both whole
    # seconds read from the same clock, but they are taken at different moments.
    printf '%s\n' "$lines" | awk -F '\t' -v m="$((m + 2))" '$1 <= m' \
      | grep -E -- "qa-full-reports/${re}([^A-Za-z0-9._-]|\$)" >/dev/null || continue
    [ "$m" -gt "$best_m" ] && { best="$f"; best_m="$m"; }
  done
  [ -n "$best" ] && printf '%s\n' "$best"
  return 0
}

# _qfl_safe_name <name> <max> — name cut to [A-Za-z0-9._-] and max characters.
_qfl_safe_name() {
  printf '%s' "$1" | LC_ALL=C tr -cd 'A-Za-z0-9._-' | cut -c1-"$2"
}

# qfl_unadopted_reports <cwd> <transcript...> — fresh reports in the cwd repo's
# worktrees, one "<worktree-dir>/qa-full-reports/<name>" per line, unique, for
# the hook's "wrote no report" message when qfl_report_path found none of them
# (a computed name, or a parallel session). Both parts are cut to
# [A-Za-z0-9._-] (a name stem to 70 characters, then .md): the repo controls
# them and the agent reads the message, so a name must not be able to carry a
# sentence. A path holding a newline is skipped.
qfl_unadopted_reports() {
  local cwd="$1" start f b w
  shift
  start="$(qfl_run_start "$@")"
  [ -n "$start" ] || return 0
  _qfl_fresh_worktree_reports "$cwd" "$start"
  for f in ${_QFL_RF[@]+"${_QFL_RF[@]}"}; do
    case "$f" in *$'\n'*) continue ;; esac
    b="$(_qfl_safe_name "${f##*/}" 1000)"; b="${b%.md}"
    b="$(_qfl_safe_name "$b" 70)"
    w="${f%/qa-full-reports/*}"; w="$(_qfl_safe_name "${w##*/}" 60)"
    [ -n "$b" ] && printf '%s/qa-full-reports/%s.md\n' "${w:-.}" "$b"
  done | LC_ALL=C sort -u
  return 0
}
