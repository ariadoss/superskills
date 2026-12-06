#!/usr/bin/env bats
# setup's walk_flat_claude hands link_claude_filtered the skill's frontmatter
# name (skill_name_from <SKILL.md> <dir>, directory only as a fallback), and
# skill_selected is asked about THAT name. So PACK_CODING_GSTACK must list
# derived names (gstack's ship/ directory declares `name: gstack-ship`), and a
# listed name no gstack skill derives (cso, deleted upstream) links nothing.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  source "$REPO_ROOT/scripts/lib/skills-lib.sh"
  LIVE="$HOME/.claude/skills/gstack"
  VENDOR="$REPO_ROOT/vendor/gstack"
}

# derived_names <tree>: the name setup would select on, one per gstack skill.
derived_names() {
  local md dir
  for md in "$1"/*/SKILL.md; do
    [ -f "$md" ] || continue
    dir="$(dirname "$md")"
    [ -L "$dir" ] && continue
    skill_name_from "$md" "$(basename "$dir")"
    printf '\n'
  done
}

# unresolved <tree>: listed names no skill in <tree> derives.
unresolved() {
  local derived name out=""
  derived="$(derived_names "$1")"
  for name in $PACK_CODING_GSTACK; do
    printf '%s\n' "$derived" | grep -qx -- "$name" || out="$out $name"
  done
  printf '%s' "$out"
}

@test "every PACK_CODING_GSTACK name is the derived name of a skill in the live gstack install" {
  # Hollow without a clone, so say so instead of passing.
  [ -d "$LIVE" ] || skip "no live gstack install at $LIVE"
  run unresolved "$LIVE"
  [ -z "$output" ] || { echo "derived by no live skill:$output"; false; }
}

@test "every PACK_CODING_GSTACK name is the derived name of a skill in vendor/gstack" {
  # The snapshot is the CI-safe copy but lags upstream. While it is older than
  # the live clone it would validate a stale world (it still has cso), so it
  # is skipped loudly, never silently passed.
  if [ -f "$LIVE/VERSION" ] && [ "$(printf '%s\n%s\n' "$(cat "$VENDOR/VERSION")" "$(cat "$LIVE/VERSION")" | sort -V | head -1)" != "$(cat "$LIVE/VERSION")" ]; then
    skip "vendor/gstack snapshot is behind live: run ./scripts/sync-gstack.sh"
  fi
  run unresolved "$VENDOR"
  [ -z "$output" ] || { echo "derived by no vendor skill:$output"; false; }
}
