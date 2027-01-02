#!/usr/bin/env bash
# export-fundraising.sh [OUTDIR]: publish the canonical two-skill pack as a
# standalone GitHub repository. Only the two SKILL.md files and the explicit
# distribution files are owned; a checkout's .git and other files survive.
set -euo pipefail
SRC_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$SRC_ROOT/dist/fundraising-skills}"
. "$SRC_ROOT/scripts/lib/export-lib.sh"

SKILLS=(create-pitch-deck review-pitch-deck)
for name in "${SKILLS[@]}"; do
  file="$SRC_ROOT/fundraising-skills/$name/SKILL.md"
  [ -f "$file" ] || { echo "missing skill: $file" >&2; exit 1; }
  git -C "$SRC_ROOT" ls-files --error-unmatch "fundraising-skills/$name/SKILL.md" >/dev/null 2>&1 || {
    echo "refusing to export untracked skill: $file" >&2; exit 1;
  }
done

mkdir -p "$OUT"
OUT="$(cd "$OUT" && pwd -P)"
export_refuse_source_overlap || exit 1
for dest in "${SKILLS[@]}" README.md LICENSE .gitignore; do
  [ ! -L "$OUT/$dest" ] || { echo "refusing symlinked export destination: $OUT/$dest" >&2; exit 1; }
done

for name in "${SKILLS[@]}"; do
  rm -rf "${OUT:?}/$name"
  mkdir -p "$OUT/$name"
  cp "$SRC_ROOT/fundraising-skills/$name/SKILL.md" "$OUT/$name/SKILL.md"
  cmp -s "$SRC_ROOT/fundraising-skills/$name/SKILL.md" "$OUT/$name/SKILL.md" || {
    echo "export FAILED: $name/SKILL.md differs from source" >&2; exit 1;
  }
done
cp "$SRC_ROOT/scripts/fundraising-dist/README.md" "$OUT/README.md"
cp "$SRC_ROOT/scripts/fundraising-dist/.gitignore" "$OUT/.gitignore"
cp "$SRC_ROOT/LICENSE" "$OUT/LICENSE"
printf 'exported to %s (2 skills, byte-identical to fundraising-skills/)\n' "$OUT"
