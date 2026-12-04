#!/usr/bin/env bash
# export-design.sh [OUTDIR]: assemble the standalone `design-skills` repo tree
# from this repo, which is the single source of truth for the ten design-*
# skills. A pure copy, like the other exports: each design-skills/<name>/
# lands as <name>/ (SKILL.md plus any helper file, such as
# design-slop-check/phone-check.html), byte-identical. The export owns those ten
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

for n in "${SKILLS[@]}"; do
  rm -rf "${OUT:?}/$n"
  mkdir -p "$OUT/$n"
  cp -R "$SRC_ROOT/design-skills/$n/." "$OUT/$n/"
done
rm -rf "${OUT:?}/assets"
cp -R "$DIST/assets" "$OUT/assets"
cp "$DIST/README.md"  "$OUT/README.md"
cp "$DIST/.gitignore" "$OUT/.gitignore"
cp "$SRC_ROOT/LICENSE" "$OUT/LICENSE"

for n in "${SKILLS[@]}"; do
  diff -rq "$SRC_ROOT/design-skills/$n" "$OUT/$n" >/dev/null \
    || { echo "export FAILED: $n/ differs from its source" >&2; exit 1; }
done

printf 'exported to %s (%s skills, byte-identical to design-skills/)\n' "$OUT" "${#SKILLS[@]}"
