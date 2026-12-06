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
# A `$(...)` or backtick inside a leading echo/printf is checked on the raw text.

# rm -rf targets that need no confirmation: scratch space and build output.
DESTRUCTIVE_SAFE_RM_DIRS="node_modules dist build target coverage .next .nuxt .cache __pycache__ .pytest_cache .turbo out"

destructive_maybe() {
  case "$1" in
    *rm* | *git* | *[Dd][Rr][Oo][Pp]* | *kubectl* | *docker*) return 0 ;;
  esac
  return 1
}

# One linear pass (a single awk process). Splits CMD on newline and ; & |
# outside quotes and prints, per segment: raw, US (0x1f), quote-blanked, RS (0x1e).
# Quote-blanked means the inside of '...' and "..." is replaced with spaces.
_dp_segments() {
  CMD="$1" awk '
    BEGIN {
      s = ENVIRON["CMD"]; n = length(s); q = ""; raw = ""; blk = ""
      for (i = 1; i <= n; i++) {
        c = substr(s, i, 1)
        if (q != "") {
          raw = raw c
          if (c == q) { q = ""; blk = blk c } else blk = blk " "
        } else if (c == "\047" || c == "\"") {
          q = c; raw = raw c; blk = blk c
        } else if (c == ";" || c == "&" || c == "|" || c == "\n") {
          printf "%s\037%s\036", raw, blk; raw = ""; blk = ""
        } else { raw = raw c; blk = blk c }
      }
      printf "%s\037%s\036", raw, blk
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
# target not known safe.
_dp_rm_rf_unsafe() {
  local -a w; local t rec=0 frc=0 seen=0 start=0 i
  read -r -a w <<< "$1"
  for ((i = 0; i < ${#w[@]}; i++)); do
    t="${w[i]##*[(\"\'\`]}"
    case "$t" in rm | */rm) start=$((i + 1)); seen=1; break ;; esac
  done
  [ "$seen" = 1 ] || return 1
  for ((i = start; i < ${#w[@]}; i++)); do
    t="${w[i]//[\'\"]/}"
    case "$t" in
      --recursive) rec=1 ;;
      --force) frc=1 ;;
      --*) ;;
      -*) [[ "$t" == *[rR]* ]] && rec=1; [[ "$t" == *f* ]] && frc=1 ;;
    esac
  done
  [ "$rec" = 1 ] && [ "$frc" = 1 ] || return 1
  for ((i = start; i < ${#w[@]}; i++)); do
    t="${w[i]//[\'\"]/}"; t="${t%)}"
    [[ "$t" == -* ]] && continue
    _dp_rm_target_safe "$t" || return 0
  done
  return 1
}

# $1 raw segment, $2 quote-blanked segment
_dp_segment_reason() {
  local seg="$1" blank="$2"
  local ws='[[:space:]]' lead='(^|[[:space:](])'
  # A leading echo/printf only prints text, unless it expands $(...) or backticks.
  if [[ "$blank" =~ ^$ws*(echo|printf)($ws|$) ]]; then
    case "$seg" in
      *'$('* | *'`'*) blank="$seg" ;;
      *) return 1 ;;
    esac
  fi

  if [[ "$blank" =~ $lead(/[^[:space:]]*/)?rm$ws ]] && _dp_rm_rf_unsafe "$seg"; then
    echo "rm -rf on a path outside /tmp and the build dirs"; return 0
  fi
  # Force: --force, a short flag holding f, or a +refspec. --force-with-lease is
  # not matched, and does not hide a separate force flag in the same push.
  if [[ "$blank" =~ $lead(/[^[:space:]]*/)?git($ws+[^|;]*)?$ws+push($ws|$) ]] \
     && [[ "$blank" =~ $ws(--force|-[a-zA-Z]*f[a-zA-Z]*|\+[^[:space:]]+)($ws|$|\)) ]]; then
    echo "git force push (use --force-with-lease)"; return 0
  fi
  if [[ "$blank" =~ $lead(/[^[:space:]]*/)?git($ws+[^|;]*)?$ws+reset($ws+[^;&|]*)?$ws--hard($ws|$|\)) ]]; then
    echo "git reset --hard discards uncommitted work"; return 0
  fi
  if [[ "$blank" =~ $lead(/[^[:space:]]*/)?git($ws+[^;&|]*)?$ws+clean($ws+[^;&|]*)?$ws(--force|-[a-zA-Z]*f[a-zA-Z]*)($ws|$|\)) ]] \
     && ! [[ "$blank" =~ $ws(-[a-zA-Z]*n[a-zA-Z]*|--dry-run)($ws|$|\)) ]]; then
    echo "git clean -f deletes untracked files"; return 0
  fi
  if [[ "$blank" =~ $lead(/[^[:space:]]*/)?git($ws+[^;&|]*)?$ws+checkout$ws+--$ws+\.($ws|$|\)) ]]; then
    echo "git checkout -- . discards all unstaged changes"; return 0
  fi
  if [[ "$seg" =~ [Dd][Rr][Oo][Pp]$ws+([Tt][Aa][Bb][Ll][Ee]|[Dd][Aa][Tt][Aa][Bb][Aa][Ss][Ee])($ws|\;|\"|\'|$) ]] \
     && [[ "$blank" =~ $lead(psql|mysql|mariadb|sqlite3|sqlcmd|mongosh|duckdb|clickhouse-client|cockroach|usql|sudo)($ws|$) ]]; then
    echo "DROP TABLE/DATABASE statement"; return 0
  fi
  if [[ "$blank" =~ $lead(/[^[:space:]]*/)?kubectl($ws+[^;&|]*)?$ws+delete($ws|$) ]]; then
    echo "kubectl delete removes cluster resources"; return 0
  fi
  if [[ "$blank" =~ $lead(/[^[:space:]]*/)?docker$ws+system$ws+prune($ws|$) ]]; then
    echo "docker system prune removes unused images, containers and volumes"; return 0
  fi
  return 1
}

destructive_reason() {
  local raw blank reason
  while IFS= read -r -d $'\036' rec; do
    raw="${rec%%$'\037'*}"; blank="${rec#*$'\037'}"
    reason="$(_dp_segment_reason "$raw" "$blank")" && { printf '%s' "$reason"; return 0; }
  done < <(_dp_segments "$1")
  return 1
}
