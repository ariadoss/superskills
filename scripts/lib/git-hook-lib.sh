#!/usr/bin/env bash
# git-hook-lib.sh — installs the superskills pre-push dispatcher into a repo.
# The dispatcher runs scripts/prepush-gate.sh, then whatever pre-push hook was
# there before (kept as pre-push.chained). Nothing is ever overwritten.

GH_MARKER="# superskills pre-push dispatcher (managed by setup --git-hooks)"

# gh_is_dispatcher <hook> — true only when line 2 is our marker, so a foreign
# hook that merely mentions us is never treated as ours.
gh_is_dispatcher() { [ -f "$1" ] && [ "$(sed -n 2p "$1" 2>/dev/null)" = "$GH_MARKER" ]; }

# gh_advice <why> <gate> — how to wire the gate by hand.
gh_advice() {
  echo "git-hooks: $1, so no hook was installed there." >&2
  echo "git-hooks: call \"$2\" \"\$@\" from your own pre-push hook, passing git's stdin through, and stop on a non-zero exit." >&2
}

# gh_write_dispatcher <path> <gate>
gh_write_dispatcher() {
  local tmp="$1.$$"
  {
    printf '#!/usr/bin/env bash\n%s\n' "$GH_MARKER"
    printf 'g=%q\n' "$2"
    cat <<'DISPATCH'
input="$(cat)"
replay() { [ -z "$input" ] || printf '%s\n' "$input"; }
if [ -x "$g" ]; then
  replay | "$g" "$@" || exit 1
else
  echo "superskills pre-push: $g is missing, so this push is NOT scanned (re-run ./setup --git-hooks)" >&2
fi
chained="$(dirname "$0")/pre-push.chained"
[ -x "$chained" ] || exit 0
replay | "$chained" "$@"
DISPATCH
  } > "$tmp" && chmod +x "$tmp" && mv "$tmp" "$1"
}

# gh_install_dispatcher <repo> <gate> — 0 installed, 1 refused.
gh_install_dispatcher() {
  local repo="$1" gate="$2" common dir hook
  common="$(git -C "$repo" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" \
    || { echo "git-hooks: $repo is not a git repo" >&2; return 1; }
  dir="$(git -C "$repo" rev-parse --path-format=absolute --git-path hooks)" || return 1
  # Only a hooks dir that belongs to this repo alone: a dir in the work tree
  # (husky) would dirty it, and a shared core.hooksPath would hit every repo.
  case "$dir/" in
    "$common"/*) : ;;
    *) gh_advice "$repo uses the hooks dir $dir (core.hooksPath)" "$gate"; return 1 ;;
  esac
  mkdir -p "$dir" || return 1
  hook="$dir/pre-push"
  if { [ -e "$hook" ] || [ -L "$hook" ]; } && ! gh_is_dispatcher "$hook"; then
    if [ -e "$hook.chained" ] || [ -L "$hook.chained" ]; then
      gh_advice "$hook and $hook.chained both exist and neither may be overwritten" "$gate"
      return 1
    fi
    [ -x "$hook" ] || echo "git-hooks: $hook is not executable, so git was not running it; it is kept and still will not run" >&2
    mv "$hook" "$hook.chained" || return 1
    echo "git-hooks: kept the existing hook as $hook.chained; it still runs after the scan"
  fi
  gh_write_dispatcher "$hook" "$gate" || return 1
  echo "git-hooks: pre-push hook installed in $dir"
}
