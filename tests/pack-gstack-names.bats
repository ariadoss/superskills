#!/usr/bin/env bats
# PACK_CODING_GSTACK holds gstack DIRECTORY names: setup's walk_flat_claude
# passes basename(dirname(SKILL.md)) to skill_selected. The link that results
# is named by the SKILL.md frontmatter `name:` (ship -> gstack-ship), so a
# directory entry is right even when the frontmatter name differs. A name with
# no directory in the gstack tree is never linked and silently does nothing.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  source "$REPO_ROOT/scripts/lib/skills-lib.sh"
}

missing_dirs() {
  local tree="$1" name out=""
  for name in $PACK_CODING_GSTACK; do
    [ -f "$tree/$name/SKILL.md" ] || out="$out $name"
  done
  printf '%s' "$out"
}

@test "every PACK_CODING_GSTACK name is a skill directory in the vendor/gstack snapshot" {
  run missing_dirs "$REPO_ROOT/vendor/gstack"
  [ -z "$output" ] || { echo "no directory for:$output"; false; }
}

@test "every PACK_CODING_GSTACK name is a skill directory in the live gstack install" {
  # The snapshot can lag upstream (it did when cso was deleted), so check the
  # live clone too when one exists. Skipped on machines without it.
  [ -d "$HOME/.claude/skills/gstack" ] || skip "no live gstack install"
  run missing_dirs "$HOME/.claude/skills/gstack"
  [ -z "$output" ] || { echo "no directory for:$output"; false; }
}
