#!/usr/bin/env bats

setup() {
  ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  EXPORT="$ROOT/scripts/export-fundraising.sh"
  OUT="$BATS_TEST_TMPDIR/out"
}

@test "exports two byte-identical skills with a guide backlink" {
  run bash "$EXPORT" "$OUT"
  [ "$status" -eq 0 ]
  for name in create-pitch-deck review-pitch-deck; do
    cmp "$ROOT/fundraising-skills/$name/SKILL.md" "$OUT/$name/SKILL.md"
  done
  grep -q 'https://hyperion360.com/blog/the-art-and-science-of-pitching-investors' "$OUT/README.md"
  [ -f "$OUT/LICENSE" ]
  [ -f "$OUT/.gitignore" ]
}

@test "re-export replaces owned skills and preserves unrelated checkout files" {
  bash "$EXPORT" "$OUT" >/dev/null
  mkdir -p "$OUT/.git"
  printf 'ref: refs/heads/main\n' > "$OUT/.git/HEAD"
  echo stale > "$OUT/create-pitch-deck/OLD.md"
  echo keep > "$OUT/NOTES.local.md"
  bash "$EXPORT" "$OUT" >/dev/null
  [ ! -e "$OUT/create-pitch-deck/OLD.md" ]
  [ -f "$OUT/NOTES.local.md" ]
  [ -f "$OUT/.git/HEAD" ]
}

@test "refuses source overlap and symlinked owned paths" {
  run bash "$EXPORT" "$ROOT/fundraising-skills"
  [ "$status" -ne 0 ]
  [[ "$output" == *"refusing"* ]] || false
  mkdir -p "$OUT" "$BATS_TEST_TMPDIR/elsewhere"
  ln -s "$BATS_TEST_TMPDIR/elsewhere" "$OUT/create-pitch-deck"
  run bash "$EXPORT" "$OUT"
  [ "$status" -ne 0 ]
  [[ "$output" == *"refusing symlinked"* ]] || false
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/elsewhere")" ]
}
