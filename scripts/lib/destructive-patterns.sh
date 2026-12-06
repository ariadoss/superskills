#!/usr/bin/env bash
# destructive-patterns.sh: the one list of destructive shell commands that
# scripts/destructive-guard.sh asks the user to confirm. Source it; it only
# defines functions and never runs, evals or expands the command it inspects.
#
#   destructive_reason CMD   prints a short reason and returns 0 when CMD holds
#                            a destructive command; returns 1 otherwise.

# rm -rf targets that need no confirmation: scratch space and build output.
DESTRUCTIVE_SAFE_RM_DIRS="node_modules dist build target coverage .next .nuxt .cache __pycache__ .pytest_cache .turbo out"

# Replace the inside of '...' and "..." with spaces so a quoted string cannot match.
_dp_blank_quotes() {
  local s="$1" out="" ch q="" i
  for ((i = 0; i < ${#s}; i++)); do
    ch="${s:i:1}"
    if [ -n "$q" ]; then
      if [ "$ch" = "$q" ]; then q=""; out+="$ch"; else out+=" "; fi
    elif [ "$ch" = "'" ] || [ "$ch" = '"' ]; then
      q="$ch"; out+="$ch"
    else
      out+="$ch"
    fi
  done
  printf '%s' "$out"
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

# rm with both recursive and force flags and at least one target not known safe.
_dp_rm_rf_unsafe() {
  local -a w; local t rec=0 frc=0 seen=0 start=0 i
  read -r -a w <<< "$1"
  for ((i = 0; i < ${#w[@]}; i++)); do
    [ "${w[i]}" = "rm" ] && { start=$((i + 1)); seen=1; break; }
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
    t="${w[i]//[\'\"]/}"
    [[ "$t" == -* ]] && continue
    _dp_rm_target_safe "$t" || return 0
  done
  return 1
}

_dp_segment_reason() {
  local seg="$1" blank
  local ws='[[:space:]]'
  blank="$(_dp_blank_quotes "$seg")"
  # A leading echo/printf only prints text; never a destructive command.
  [[ "$blank" =~ ^$ws*(echo|printf)($ws|$) ]] && return 1

  if [[ "$blank" =~ (^|$ws)rm$ws ]] && _dp_rm_rf_unsafe "$seg"; then
    echo "rm -rf on a path outside /tmp and the build dirs"; return 0
  fi
  if [[ "$blank" =~ (^|$ws)git($ws+[^|;]*)?$ws+push($ws|$) ]] \
     && [[ "$blank" =~ $ws(--force|-[a-zA-Z]*f[a-zA-Z]*)($ws|$) ]] \
     && ! [[ "$blank" =~ $ws--force-with-lease ]]; then
    echo "git force push (use --force-with-lease)"; return 0
  fi
  if [[ "$blank" =~ (^|$ws)git($ws+-[^[:space:]]+($ws+[^-[:space:]][^[:space:]]*)?)*$ws+reset($ws+[^;&|]*)?$ws--hard($ws|$) ]]; then
    echo "git reset --hard discards uncommitted work"; return 0
  fi
  if [[ "$blank" =~ (^|$ws)git($ws+[^;&|]*)?$ws+clean$ws+-[a-zA-Z]*f ]] \
     && ! [[ "$blank" =~ $ws(-[a-zA-Z]*n|--dry-run)($ws|$) ]]; then
    echo "git clean -f deletes untracked files"; return 0
  fi
  if [[ "$blank" =~ (^|$ws)git($ws+[^;&|]*)?$ws+checkout$ws+--$ws+\.($ws|$) ]]; then
    echo "git checkout -- . discards all unstaged changes"; return 0
  fi
  if [[ "$seg" =~ [Dd][Rr][Oo][Pp]$ws+([Tt][Aa][Bb][Ll][Ee]|[Dd][Aa][Tt][Aa][Bb][Aa][Ss][Ee])($ws|\;|\"|\'|$) ]] \
     && [[ "$blank" =~ (^|$ws)(psql|mysql|mariadb|sqlite3|sqlcmd|mongosh|duckdb|clickhouse-client|cockroach|usql|sudo)($ws|$) ]]; then
    echo "DROP TABLE/DATABASE statement"; return 0
  fi
  if [[ "$blank" =~ (^|$ws)kubectl($ws+[^;&|]*)?$ws+delete($ws|$) ]]; then
    echo "kubectl delete removes cluster resources"; return 0
  fi
  if [[ "$blank" =~ (^|$ws)docker$ws+system$ws+prune($ws|$) ]]; then
    echo "docker system prune removes unused images, containers and volumes"; return 0
  fi
  return 1
}

destructive_reason() {
  local cmd="$1" seg reason
  # Split on newline and ; & | outside quotes (quotes blanked first so offsets line up).
  local blank; blank="$(_dp_blank_quotes "$cmd")"
  local start=0 i ch
  local -a segs=()
  for ((i = 0; i <= ${#blank}; i++)); do
    ch="${blank:i:1}"
    if [ -z "$ch" ] || [ "$ch" = ";" ] || [ "$ch" = "&" ] || [ "$ch" = "|" ] || [ "$ch" = $'\n' ]; then
      segs+=("${cmd:start:i-start}"); start=$((i + 1))
    fi
  done
  for seg in "${segs[@]}"; do
    reason="$(_dp_segment_reason "$seg")" && { printf '%s' "$reason"; return 0; }
  done
  return 1
}
