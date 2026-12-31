#!/usr/bin/env bash
# secrets-gate-lib.sh: scan unpushed commits for secrets with gitleaks.
sg_available() { command -v gitleaks >/dev/null 2>&1; }

# sg_target_dir <command> <cwd>: the directory a push command acts on.
sg_target_dir() {
  local cmd="$1" cwd="$2" dir="$2"
  if [[ "$cmd" =~ (^|[\;\&\|[:space:]])cd[[:space:]]+([^\;\&\|[:space:]]+) ]]; then dir="${BASH_REMATCH[2]}"; fi
  if [[ "$cmd" =~ git[[:space:]]+-C[[:space:]]+([^[:space:]]+) ]]; then dir="${BASH_REMATCH[1]}"; fi
  dir="${dir//\"/}"; dir="${dir//\'/}"; dir="${dir/#\~/$HOME}"
  [[ "$dir" = /* ]] || dir="$cwd/$dir"
  printf '%s\n' "$dir"
}

# sg_scan_log <config> <rev args...>: scan the commits those `git log` args
# select. Prints "file:line rule" per leak (values redacted). Returns 0 clean,
# 1 leaks, 2 scanner error (a broken scanner never reads as clean).
sg_scan_log() {
  local cfg="$1" out rc opts gitdir
  shift
  local -x GIT_NO_REPLACE_OBJECTS=1   # a push sends the originals
  gitdir="$(git rev-parse --absolute-git-dir)" || return 2
  # gitleaks exits 0 when git itself rejects the range, so prove it first.
  git rev-list --max-count=1 "$@" >/dev/null 2>&1 || { echo "git cannot read the range: $*"; return 2; }
  # The pushed repo's attributes and the user's config must not blank a diff:
  # binary or -diff files, textconv drivers, color codes, log.showroot=false.
  opts="--text --no-textconv --no-ext-diff --no-color --root $*"
  # remerge shows what a merge commit changed by hand (conflict resolutions),
  # which plain `git log -p` leaves out. Needs git 2.36.
  if git log -1 --diff-merges=remerge --format= HEAD >/dev/null 2>&1; then opts="--diff-merges=remerge $opts"; fi
  out="$(mktemp)" || return 2
  # Scan from the git dir: gitleaks honors a .gitleaksignore in the dir it scans.
  GIT_DIR="$gitdir" gitleaks git --no-banner --redact --exit-code 42 --config "$cfg" \
    --ignore-gitleaks-allow --gitleaks-ignore-path /dev/null \
    --log-opts="$opts" \
    -r "$out" --report-format json "$gitdir" >/dev/null 2>"$out.err"
  rc=$?
  case "$rc" in
    0)  rm -f "$out" "$out.err"; return 0 ;;
    42) jq -r '.[] | "\(.File):\(.StartLine) \(.RuleID)"' "$out" 2>/dev/null
        rm -f "$out" "$out.err"; return 1 ;;
    *)  head -c 400 "$out.err"; rm -f "$out" "$out.err"; return 2 ;;
  esac
}

# sg_scan_unpushed <config>: every local branch and tag no remote holds.
sg_scan_unpushed() {
  # A repo with no commits has nothing to scan.
  [ -n "$(git for-each-ref --count=1 refs/heads refs/tags)" ] || return 0
  sg_scan_log "$1" --branches --tags --not --remotes
}
