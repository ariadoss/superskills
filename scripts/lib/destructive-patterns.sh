#!/usr/bin/env bash
# destructive-patterns.sh: the one list of destructive shell commands that
# scripts/destructive-guard.sh asks the user to confirm. Source it; it only
# defines functions and never runs, evals or expands the command it inspects.
#
#   destructive_maybe CMD    cheap test: returns 0 when CMD mentions a trigger
#                            word at all (false positives fine, no false negatives).
#   destructive_reason CMD   prints a short reason and returns 0 when CMD holds
#                            a destructive command; returns 1 otherwise.
#
# Known gap: nothing inside `bash -c "..."`, xargs or eval strings is inspected.
# Known limits, not chased: each segment is judged in its own subshell, so ~6000
# short segments (~96KB) take ~8s; a single 100KB word is quadratic.
# A `$(...)` or backtick inside a leading echo/printf is checked on the raw text.
# Quoting tricks are not chased: git reset "--hard", $'...' and ANSI-C words slip through.

# rm -rf targets that need no confirmation: scratch space and build output.
DESTRUCTIVE_SAFE_RM_DIRS="node_modules dist build target coverage .next .nuxt .cache __pycache__ .pytest_cache .turbo out"

destructive_maybe() {
  case "$1" in
    *rm* | *git* | *[Dd][Rr][Oo][Pp]* | *kubectl* | *docker*) return 0 ;;
  esac
  return 1
}

# One awk process. Splits CMD on newline and ; & | outside quotes and prints,
# per segment: raw, US (0x1f), quote-blanked, RS (0x1e). Quote-blanked means the
# inside of '...' and "..." is replaced with spaces. A backslash escapes the next
# character outside quotes and inside double quotes. Text is copied in whole
# runs at quote and separator boundaries, never character by character, so the
# cost grows with the number of quotes and separators, not with every byte.
_dp_segments() {
  CMD="$1" awk '
    function sp(k) { return substr(SP, 1, k) }
    BEGIN {
      s = ENVIRON["CMD"]; n = length(s)
      SP = " "; while (length(SP) < n + 1) SP = SP SP
      q = ""; seg = 1; plain = 1; blk = ""; cs = 0
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (q != "") {
          if (q == "\"" && c == "\\") { i++; continue }
          if (c == q) { blk = blk sp(i - cs); plain = i; q = "" }
        } else if (c == "\\") { i++
        } else if (c == "\047" || c == "\"") {
          blk = blk substr(s, plain, i - plain + 1); cs = i + 1; q = c
        } else if (c == ";" || c == "&" || c == "|" || c == "\n") {
          blk = blk substr(s, plain, i - plain)
          printf "%s\037%s\036", substr(s, seg, i - seg), blk
          seg = i + 1; plain = i + 1; blk = ""
        }
      }
      if (q != "") blk = blk sp(n + 1 - cs); else blk = blk substr(s, plain, n + 1 - plain)
      printf "%s\037%s\036", substr(s, seg, n + 1 - seg), blk
    }'
}

# True when an rm target is scratch space or a plain build dir below the cwd.
_dp_rm_target_safe() {
  local t="$1" d
  case "$t" in
    *..*) return 1 ;;
    /tmp/?* | /private/tmp/?*) return 0 ;;
    /* | "~"* | "$"*) return 1 ;;
  esac
  t="${t#./}"; t="${t%/}"
  for d in $DESTRUCTIVE_SAFE_RM_DIRS; do
    [ "$t" = "$d" ] && return 0
  done
  return 1
}

# rm (also /bin/rm, (rm) with both recursive and force flags and at least one
# target not known safe. Iterates with for-in: indexing a bash array is O(index).
_dp_rm_rf_unsafe() {
  local -a w tg=(); local x t rec=0 frc=0 seen=0
  read -r -a w <<< "$1"
  for x in "${w[@]}"; do
    t="${x//[\'\"]/}"
    if [ "$seen" = 0 ]; then
      t="${x##*[(\"\'\`\\]}"
      case "$t" in rm | */rm) seen=1 ;; esac
      continue
    fi
    case "$t" in
      --recursive) rec=1 ;;
      --force) frc=1 ;;
      --*) ;;
      -*) [[ "$t" == *[rR]* ]] && rec=1; [[ "$t" == *f* ]] && frc=1 ;;
      *) t="${t%)}"; tg+=("${t%\`}") ;;
    esac
  done
  [ "$seen" = 1 ] && [ "$rec" = 1 ] && [ "$frc" = 1 ] || return 1
  for t in "${tg[@]}"; do
    _dp_rm_target_safe "$t" || return 0
  done
  return 1
}

# Words of a quote-blanked segment into the array DP_W, with substitution
# openers "(" and backtick and trailing ")" or backtick stripped. Word-based
# matching with for-in loops keeps the cost linear in the segment length.
_dp_words() {
  local -a raw; local x t
  read -r -a raw <<< "$1"
  DP_W=()
  for x in "${raw[@]}"; do
    t="${x#"${x%%[!(\`\"$]*}"}"; t="${t%"${t##*[!)\`\"]}"}"
    [ -n "$t" ] && DP_W+=("$t")
  done
}

# Prints the reason for a git destructive subcommand found in DP_W, if any.
_dp_git_reason() {
  local w st=0 sub="" prev="" force=0 dry=0 hard=0 plus=0 co=0
  for w in "${DP_W[@]}"; do
    case "$st" in
      0) [ "${w##*/}" = git ] && st=1 ;;
      1) case "$w" in push | reset | clean | checkout) sub="$w"; st=2 ;; esac ;;
      *)
        case "$w" in
          --force) force=1 ;;
          --dry-run) dry=1 ;;
          --hard) hard=1 ;;
          --*) ;;
          -*) [[ "$w" == *f* ]] && force=1; [[ "$w" == *n* ]] && dry=1 ;;
          +?* | *:+?*) plus=1 ;;
          .) [ "$prev" = "--" ] && co=1 ;;
        esac
        prev="$w" ;;
    esac
  done
  case "$sub" in
    push) [ $((force + plus)) -gt 0 ] && { echo "git force push (use --force-with-lease)"; return 0; } ;;
    reset) [ "$hard" = 1 ] && { echo "git reset --hard discards uncommitted work"; return 0; } ;;
    clean) [ "$force" = 1 ] && [ "$dry" = 0 ] && { echo "git clean -f deletes untracked files"; return 0; } ;;
    checkout) [ "$co" = 1 ] && { echo "git checkout -- . discards all unstaged changes"; return 0; } ;;
  esac
  return 1
}

# True when word $1 appears as a command name (path prefix allowed) and word $2
# appears somewhere after it.
_dp_word_pair() {
  local w st=0
  for w in "${DP_W[@]}"; do
    if [ "$st" = 0 ]; then
      [ "${w##*/}" = "$1" ] && st=1
    elif [ "$w" = "$2" ]; then
      return 0
    fi
  done
  return 1
}

# $1 raw segment, $2 quote-blanked segment
_dp_segment_reason() {
  local seg="$1" blank="$2" ws='[[:space:]]'
  # A leading echo/printf only prints text, unless it expands $(...) or backticks.
  if [[ "$blank" =~ ^$ws*(echo|printf)($ws|$) ]]; then
    case "$seg" in
      *'$('* | *'`'*) blank="$seg" ;;
      *) return 1 ;;
    esac
  fi
  local rm_re='(^|[[:space:](`/\\])rm[[:space:]]'
  if [[ "$blank" =~ $rm_re ]] && _dp_rm_rf_unsafe "$seg"; then
    echo "rm -rf on a path outside /tmp and the build dirs"; return 0
  fi
  case "$blank$seg" in
    *git* | *kubectl* | *docker*) _dp_words "$blank" ;;
    *) return 1 ;;
  esac
  case "$blank" in
    *git*) _dp_git_reason && return 0 ;;
  esac
  case "$blank" in
    *kubectl*) _dp_word_pair kubectl delete && { echo "kubectl delete removes cluster resources"; return 0; } ;;
    *docker*)
      if _dp_word_pair docker system && _dp_word_pair system prune; then
        echo "docker system prune removes unused images, containers and volumes"; return 0
      fi ;;
  esac
  return 1
}

# DROP TABLE/DATABASE/SCHEMA is judged on the whole command, because a heredoc
# or a pipe puts the SQL client and the DROP in different segments. $1 is the
# whole command, $2 every quote-blanked segment joined by spaces: a client word
# counts only outside quotes, so `echo "psql DROP TABLE x"` stays quiet.
_dp_drop_reason() {
  local ws='[[:space:]]' w
  [[ "$1" =~ [Dd][Rr][Oo][Pp]$ws+([Tt][Aa][Bb][Ll][Ee]|[Dd][Aa][Tt][Aa][Bb][Aa][Ss][Ee]|[Ss][Cc][Hh][Ee][Mm][Aa])($ws|\;|\"|\'|$) ]] || return 1
  _dp_words "$2"
  for w in "${DP_W[@]}"; do
    case "${w##*/}" in psql | mysql | mariadb | sqlite3 | sqlcmd | mongosh | duckdb | clickhouse-client | cockroach | usql)
      echo "DROP TABLE/DATABASE statement"; return 0 ;;
    esac
  done
  return 1
}

destructive_reason() {
  # Split the awk output with one IFS read into raw, blanked, raw, blanked, ...
  # (the "${x%%pat*}" and "${x#*pat}" forms are quadratic on large strings).
  local -a flat; local x seg_raw="" have=0 reason blanks=""
  IFS=$'\037\036' read -r -d '' -a flat <<< "$(_dp_segments "$1")"
  for x in "${flat[@]}"; do
    if [ "$have" = 0 ]; then seg_raw="$x"; have=1; continue; fi
    have=0
    case "$1" in *[Dd][Rr][Oo][Pp]*) blanks="$blanks $x" ;; esac
    reason="$(_dp_segment_reason "$seg_raw" "$x")" && { printf '%s' "$reason"; return 0; }
  done
  [ -n "$blanks" ] && _dp_drop_reason "$1" "$blanks" && return 0
  return 1
}
