#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  REMOTE="$BATS_TEST_TMPDIR/remote.git"
  git init -q --bare "$REMOTE"
  export FUNDRAISING_EXPORT_REMOTE="$REMOTE"
}

@test "publishes the canonical skill export and is idempotent" {
  run bash "$ROOT/scripts/publish-fundraising-export.sh"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  first="$(git --git-dir="$REMOTE" rev-parse refs/heads/main)"
  git clone -q "$REMOTE" "$BATS_TEST_TMPDIR/check"
  for name in create-pitch-deck review-pitch-deck; do
    cmp "$ROOT/fundraising-skills/$name/SKILL.md" "$BATS_TEST_TMPDIR/check/$name/SKILL.md"
  done
  grep -q 'https://hyperion360.com/blog/the-art-and-science-of-pitching-investors' "$BATS_TEST_TMPDIR/check/README.md"
  run bash "$ROOT/scripts/publish-fundraising-export.sh"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git --git-dir="$REMOTE" rev-parse refs/heads/main)" = "$first" ]
}
