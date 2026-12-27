#!/usr/bin/env bats
# /basic-review ships a review checklist so it works without gstack installed.
# It came from gstack, which has since removed the file; the copy is ours now.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  CHECKLIST="$REPO_ROOT/skills/basic-review/checklist.md"
}

@test "the checklist has every part SKILL.md tells the reviewer to use" {
  for part in 'Pass 1 (CRITICAL)' 'Pass 2 (INFORMATIONAL)' 'Suppressions'; do
    grep -qF "$part" "$CHECKLIST" || { echo "missing: $part"; return 1; }
  done
}

@test "the checklist names its gstack source, version and license" {
  head -4 "$CHECKLIST" | grep -q "garrytan/gstack" || false
  head -4 "$CHECKLIST" | grep -q "gstack 1.113.1.0" || false
  head -4 "$CHECKLIST" | grep -q "MIT" || false
}
