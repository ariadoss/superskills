#!/usr/bin/env bash
# export-design.sh [OUTDIR]: assemble the standalone `design-skills` repo tree
# from this repo, which is the single source of truth for the ten design-*
# skills. A pure copy, like the other exports: each design-skills/<name>/
# lands as <name>/ (its git-tracked files: SKILL.md plus any helper file, such
# as design-slop-check/phone-check.html), byte-identical. The export owns those ten
# directories plus README.md, LICENSE, .gitignore and assets/ (the images the
# README shows, from scripts/design-dist/assets/); everything else in a
# real checkout (.git included) is left alone.
set -euo pipefail
SRC_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$SRC_ROOT/dist/design-skills}"
. "$SRC_ROOT/scripts/lib/export-lib.sh"

SKILLS=(design-principles design-brief design-direction design-variations
        design-prototype design-system-extract design-slop-check
        design-hierarchy design-states design-polish)
DIST="$SRC_ROOT/scripts/design-dist"

for n in "${SKILLS[@]}"; do
  [ -f "$SRC_ROOT/design-skills/$n/SKILL.md" ] || { echo "no skill at design-skills/$n" >&2; exit 1; }
done

mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd -P)"
export_refuse_source_overlap || exit 1

# A symlinked destination would redirect the delete and the copy outside the
# guarded OUT tree; refuse rather than follow.
for dest in "${SKILLS[@]}" README.md LICENSE .gitignore assets; do
  [ ! -L "$OUT/$dest" ] || { echo "refusing symlinked export destination: $OUT/$dest" >&2; exit 1; }
done

# An allowlist, not a denylist: only files git tracks (committed or staged;
# their working-tree content is copied) ship, as in export-eval.sh and
# export-humanize.sh. Scratch notes, .DS_Store or a stray secret in a skill
# folder stay out of the public tree. To publish a new file, `git add` it.
tracked() { (cd "$SRC_ROOT/design-skills/$1" && git ls-files -z -- .); }

for n in "${SKILLS[@]}"; do
  rm -rf "${OUT:?}/$n"
  mkdir -p "$OUT/$n"
  tracked "$n" | while IFS= read -r -d '' f; do
    # A symlink would publish whatever it points at (or dangle in the public repo).
    [ ! -L "$SRC_ROOT/design-skills/$n/$f" ] || { echo "refusing to export symlinked file: $n/$f" >&2; exit 1; }
    mkdir -p "$OUT/$n/$(dirname "$f")"
    cp "$SRC_ROOT/design-skills/$n/$f" "$OUT/$n/$f"
  done
  untracked="$(cd "$SRC_ROOT/design-skills/$n" && git ls-files --others --exclude-standard -- .)"
  [ -z "$untracked" ] || printf '%s\n' "$untracked" | sed "s|^|not exported (untracked; git add to publish): $n/|" >&2
done
rm -rf "${OUT:?}/assets"
cp -R "$DIST/assets" "$OUT/assets"
cp "$DIST/README.md"  "$OUT/README.md"
cp "$DIST/.gitignore" "$OUT/.gitignore"
cp "$SRC_ROOT/LICENSE" "$OUT/LICENSE"

# Self-check: each skill dir holds exactly its tracked files, byte-identical.
for n in "${SKILLS[@]}"; do
  want="$(tracked "$n" | tr '\0' '\n' | LC_ALL=C sort)"
  got="$(cd "$OUT/$n" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)"
  [ "$want" = "$got" ] || { echo "export FAILED: $n/ file list differs from its tracked files" >&2; exit 1; }
  tracked "$n" | while IFS= read -r -d '' f; do
    cmp -s "$SRC_ROOT/design-skills/$n/$f" "$OUT/$n/$f" \
      || { echo "export FAILED: $n/$f differs from its source" >&2; exit 1; }
  done
done

printf 'exported to %s (%s skills, byte-identical to design-skills/)\n' "$OUT" "${#SKILLS[@]}"
