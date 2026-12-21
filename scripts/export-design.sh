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
# folder or in the README assets stay out of the public tree. To publish a new
# file, `git add` it.
tracked() { (cd "$1" && git ls-files -z -- .); }

# copy_tracked SRC_DIR DEST_DIR LABEL: replace DEST_DIR with SRC_DIR's tracked
# files, and name on stderr each untracked file it left behind.
copy_tracked() {
  local src="$1" dest="$2" label="$3" untracked
  rm -rf "${dest:?}"
  mkdir -p "$dest"
  tracked "$src" | while IFS= read -r -d '' f; do
    # A symlink would publish whatever it points at (or dangle in the public repo).
    [ ! -L "$src/$f" ] || { echo "refusing to export symlinked file: $label/$f" >&2; exit 1; }
    mkdir -p "$dest/$(dirname "$f")"
    cp "$src/$f" "$dest/$f"
  done
  untracked="$(cd "$src" && git ls-files --others --exclude-standard -- .)"
  [ -z "$untracked" ] || printf '%s\n' "$untracked" | sed "s|^|not exported (untracked; git add to publish): $label/|" >&2
}

# verify_tracked SRC_DIR DEST_DIR LABEL: DEST_DIR holds exactly SRC_DIR's
# tracked files, byte-identical.
verify_tracked() {
  local src="$1" dest="$2" label="$3" want got
  want="$(tracked "$src" | tr '\0' '\n' | LC_ALL=C sort)"
  got="$(cd "$dest" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)"
  [ "$want" = "$got" ] || { echo "export FAILED: $label/ file list differs from its tracked files" >&2; exit 1; }
  tracked "$src" | while IFS= read -r -d '' f; do
    cmp -s "$src/$f" "$dest/$f" || { echo "export FAILED: $label/$f differs from its source" >&2; exit 1; }
  done
}

for n in "${SKILLS[@]}"; do
  copy_tracked "$SRC_ROOT/design-skills/$n" "$OUT/$n" "$n"
done
copy_tracked "$DIST/assets" "$OUT/assets" assets
cp "$DIST/README.md"  "$OUT/README.md"
cp "$DIST/.gitignore" "$OUT/.gitignore"
cp "$SRC_ROOT/LICENSE" "$OUT/LICENSE"

# Self-check: each exported dir holds exactly its tracked files, byte-identical.
for n in "${SKILLS[@]}"; do
  verify_tracked "$SRC_ROOT/design-skills/$n" "$OUT/$n" "$n"
done
verify_tracked "$DIST/assets" "$OUT/assets" assets

printf 'exported to %s (%s skills, byte-identical to design-skills/)\n' "$OUT" "${#SKILLS[@]}"
