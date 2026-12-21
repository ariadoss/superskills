#!/usr/bin/env bats
# Tests for scripts/export-design.sh: regenerating the public
# ariadoss/design-skills repo from the ten design-* skills here.
#
# Same invariant as the other exports: a PURE COPY. Every exported
# <name>/SKILL.md is byte-identical to design-skills/<name>/SKILL.md, and the
# export owns only its paths, so a real checkout keeps its .git and anything
# else it holds.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  EXPORT="$REPO_ROOT/scripts/export-design.sh"
  OUT="$BATS_TEST_TMPDIR/out"
  SKILLS=(design-principles design-brief design-direction design-variations
          design-prototype design-system-extract design-slop-check
          design-hierarchy design-states design-polish)
}

@test "exports each skill as <name>/SKILL.md plus README and LICENSE" {
  run bash "$EXPORT" "$OUT"
  [ "$status" -eq 0 ]
  for n in "${SKILLS[@]}"; do
    [ -f "$OUT/$n/SKILL.md" ] || { echo "missing $n/SKILL.md"; return 1; }
  done
  [ -f "$OUT/README.md" ]
  [ -f "$OUT/LICENSE" ]
}

@test "the export is a pure copy: every SKILL.md is byte-identical to its source" {
  bash "$EXPORT" "$OUT" >/dev/null
  for n in "${SKILLS[@]}"; do
    cmp "$OUT/$n/SKILL.md" "$REPO_ROOT/design-skills/$n/SKILL.md" || { echo "differs: $n"; return 1; }
  done
  cmp "$OUT/README.md" "$REPO_ROOT/scripts/design-dist/README.md"
  cmp "$OUT/LICENSE" "$REPO_ROOT/LICENSE"
}

@test "every file a skill folder holds is exported byte-identical (design-slop-check ships phone-check.html)" {
  bash "$EXPORT" "$OUT" >/dev/null
  [ -f "$REPO_ROOT/design-skills/design-slop-check/phone-check.html" ]
  for n in "${SKILLS[@]}"; do
    diff -r "$REPO_ROOT/design-skills/$n" "$OUT/$n" || { echo "differs: $n"; return 1; }
  done
}

@test "the script verifies byte-identity itself and says so" {
  run bash "$EXPORT" "$OUT"
  [ "$status" -eq 0 ]
  [[ "$output" == *"byte-identical"* ]] || false
}

@test "exports every design-* skill the repo ships, and only those" {
  bash "$EXPORT" "$OUT" >/dev/null
  want="$(cd "$REPO_ROOT/design-skills" && ls -d design-*/ | tr -d / | grep -Ev '^design-(sprint|motion)$' | LC_ALL=C sort)"
  got="$(cd "$OUT" && ls -d */ | tr -d / | grep -v '^assets$' | LC_ALL=C sort)"
  [ "$want" = "$got" ] || { echo "want: $want"; echo "got: $got"; return 1; }
}

@test "the README names every exported skill" {
  bash "$EXPORT" "$OUT" >/dev/null
  for n in "${SKILLS[@]}"; do
    grep -q "/$n" "$OUT/README.md" || { echo "README does not mention /$n"; return 1; }
  done
}

@test "exports the README's images byte-identical, and every image the README shows" {
  bash "$EXPORT" "$OUT" >/dev/null
  for f in "$REPO_ROOT"/scripts/design-dist/assets/*; do
    cmp "$f" "$OUT/assets/$(basename "$f")" || { echo "differs or missing: $(basename "$f")"; return 1; }
  done
  shown="$(grep -o 'assets/[A-Za-z0-9._-]*' "$OUT/README.md" | LC_ALL=C sort -u)"
  [ -n "$shown" ] || { echo "README shows no image"; return 1; }
  for rel in $shown; do
    [ -f "$OUT/$rel" ] || { echo "README shows $rel, which is not exported"; return 1; }
  done
}

@test "a stale image is removed on re-export" {
  bash "$EXPORT" "$OUT" >/dev/null
  echo stale > "$OUT/assets/old.png"
  bash "$EXPORT" "$OUT" >/dev/null
  [ ! -e "$OUT/assets/old.png" ]
}

@test "re-running is idempotent" {
  bash "$EXPORT" "$OUT" >/dev/null
  first="$(cd "$OUT" && find . -type f -exec shasum {} \; | LC_ALL=C sort)"
  bash "$EXPORT" "$OUT" >/dev/null
  second="$(cd "$OUT" && find . -type f -exec shasum {} \; | LC_ALL=C sort)"
  [ "$first" = "$second" ]
}

@test "re-export preserves a real checkout's .git and files it does not own" {
  bash "$EXPORT" "$OUT" >/dev/null
  mkdir -p "$OUT/.git" && echo marker > "$OUT/.git/HEAD"
  echo "local note" > "$OUT/NOTES.local.md"
  bash "$EXPORT" "$OUT" >/dev/null
  [ "$(cat "$OUT/.git/HEAD")" = "marker" ]
  [ -f "$OUT/NOTES.local.md" ]
}

@test "a stale file inside an owned skill directory is removed on re-export" {
  bash "$EXPORT" "$OUT" >/dev/null
  echo stale > "$OUT/design-polish/OLD.md"
  bash "$EXPORT" "$OUT" >/dev/null
  [ ! -e "$OUT/design-polish/OLD.md" ]
}

@test "refuses to export into the source tree" {
  run bash "$EXPORT" "$REPO_ROOT/design-skills"
  [ "$status" -ne 0 ]
  [[ "$output" == *"refusing"* ]] || false
  [ -f "$REPO_ROOT/design-skills/design-polish/SKILL.md" ]
}

@test "refuses a symlinked owned destination" {
  mkdir -p "$OUT" "$BATS_TEST_TMPDIR/elsewhere"
  ln -s "$BATS_TEST_TMPDIR/elsewhere" "$OUT/design-polish"
  run bash "$EXPORT" "$OUT"
  [ "$status" -ne 0 ]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/elsewhere")" ]
}

# A throwaway git repo holding a copy of what the export reads, so an untracked
# file can be planted without touching the real worktree.
design_fake_repo() {
  FAKE="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$FAKE/scripts/lib" "$FAKE/design-skills"
  cp "$EXPORT" "$FAKE/scripts/"
  cp "$REPO_ROOT/scripts/lib/export-lib.sh" "$FAKE/scripts/lib/"
  cp -R "$REPO_ROOT/scripts/design-dist" "$FAKE/scripts/design-dist"
  cp "$REPO_ROOT/LICENSE" "$FAKE/LICENSE"
  for n in "${SKILLS[@]}"; do
    (cd "$REPO_ROOT/design-skills/$n" && git ls-files -z) | while IFS= read -r -d '' f; do
      mkdir -p "$FAKE/design-skills/$n/$(dirname "$f")"
      cp "$REPO_ROOT/design-skills/$n/$f" "$FAKE/design-skills/$n/$f"
    done
  done
  git -C "$FAKE" init -q
  git -C "$FAKE" add -A
}

@test "only git-tracked files are exported: an untracked file in a skill folder stays out" {
  design_fake_repo
  echo junk > "$FAKE/design-skills/design-polish/scratch-notes.md"
  mkdir -p "$FAKE/design-skills/design-slop-check/.cache"
  echo junk > "$FAKE/design-skills/design-slop-check/.cache/x"
  run bash "$FAKE/scripts/export-design.sh" "$OUT"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$OUT/design-polish/scratch-notes.md" ] || { echo "untracked file was exported"; return 1; }
  [ ! -e "$OUT/design-slop-check/.cache" ] || { echo "untracked dir was exported"; return 1; }
  # Every tracked file still ships, byte-identical.
  for n in "${SKILLS[@]}"; do
    (cd "$FAKE/design-skills/$n" && git ls-files) | while IFS= read -r f; do
      cmp "$FAKE/design-skills/$n/$f" "$OUT/$n/$f" || { echo "differs or missing: $n/$f"; exit 1; }
    done || return 1
  done
  [[ "$output" == *"byte-identical"* ]] || false
  [[ "$output" == *"scratch-notes.md"* ]] || { echo "the skipped untracked file is not named"; return 1; }
}

@test "only git-tracked README assets are exported: an untracked image stays out" {
  design_fake_repo
  echo junk > "$FAKE/scripts/design-dist/assets/draft-unreleased.png"
  run bash "$FAKE/scripts/export-design.sh" "$OUT"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$OUT/assets/draft-unreleased.png" ] || { echo "untracked asset was exported"; return 1; }
  (cd "$FAKE/scripts/design-dist/assets" && git ls-files) | while IFS= read -r f; do
    cmp "$FAKE/scripts/design-dist/assets/$f" "$OUT/assets/$f" || { echo "differs or missing: assets/$f"; exit 1; }
  done || return 1
  [[ "$output" == *"draft-unreleased.png"* ]] || { echo "the skipped untracked asset is not named"; return 1; }
}

@test "a tracked symlink in a skill folder stops the export instead of publishing its target" {
  design_fake_repo
  echo private > "$BATS_TEST_TMPDIR/outside-secret.txt"
  ln -s "$BATS_TEST_TMPDIR/outside-secret.txt" "$FAKE/design-skills/design-polish/linked.md"
  git -C "$FAKE" add design-skills/design-polish/linked.md
  run bash "$FAKE/scripts/export-design.sh" "$OUT"
  [ "$status" -ne 0 ] || { echo "export succeeded with a tracked symlink"; return 1; }
  [[ "$output" == *"refusing to export symlinked file: design-polish/linked.md"* ]] || { echo "$output"; return 1; }
  [ ! -e "$OUT/design-polish/linked.md" ] || { echo "symlink target was published"; return 1; }
}
