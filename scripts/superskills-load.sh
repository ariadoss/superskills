#!/usr/bin/env bash
# superskills-load.sh — load a skill pack's index, or one skill's full text, on demand.
# Usage: scripts/superskills-load.sh [--root <repo>] (--list | <pack> | <skill-name>)
#   --list         the packs, how many skills each holds, and where they come from
#   <pack>         a pack from --list: a count header, then one line per skill
#                  (name, description cut to 80 chars, paid services it names),
#                  no bodies, so a pack stays small
#   <skill-name>   that skill's path and full text; a name in more than one tree
#                  resolves skills/ > design-skills > marketing-skills > gstack >
#                  MengTo and the shadowed copies are named. If it names a paid
#                  service, LOCAL OPTION lines follow the text and a header
#                  line above it, `local options: N`, counts them
# gstack comes from SS_GSTACK_DIR (the install) or vendor/gstack; the MengTo
# packs from the clone (SS_MENGTO_DIR) only while it matches its vetted record,
# else from vendor/mengto-skills. Third-party text is only read and printed.
# Read-only: nothing is installed, linked, or written.
set -euo pipefail
LIB_ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
ROOT="$LIB_ROOT"
TARGET=""
LIST=0
USAGE="usage: superskills-load.sh [--root <repo>] (--list | <pack> | <skill-name>)"
while [ $# -gt 0 ]; do
  case "$1" in
    --root)   [ $# -ge 2 ] || { echo "--root needs a path" >&2; exit 2; }; ROOT="$2"; shift 2 ;;
    --root=*) ROOT="${1#--root=}"; shift ;;
    --list)   LIST=1; shift ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    -*) echo "unknown option: $1" >&2; exit 2 ;;
    *)  TARGET="$1"; shift ;;
  esac
done
[ "$LIST" -eq 1 ] || [ -n "$TARGET" ] || { echo "$USAGE" >&2; exit 2; }
# shellcheck source=scripts/lib/skills-lib.sh
. "$LIB_ROOT/scripts/lib/skills-lib.sh"
# shellcheck source=scripts/lib/gstack-install-lib.sh
. "$LIB_ROOT/scripts/lib/gstack-install-lib.sh"
# shellcheck source=scripts/lib/vet-gate-lib.sh
. "$LIB_ROOT/scripts/lib/vet-gate-lib.sh"
# shellcheck source=scripts/lib/mengto-install-lib.sh
. "$LIB_ROOT/scripts/lib/mengto-install-lib.sh"

# name|source|selector. The selector narrows a source: marketing by
# pack_category_for_path, skills by name, mengto by category directory.
PACKS="design|design|
marketing|marketing|marketing
media|marketing|media
content|skills|$PACK_CONTENT
startup|skills|$PACK_STARTUP
fundraising|fundraising|
gstack|gstack|
web|mengto|web-design ui
3d|mengto|3d
games|mengto|game-development game-combat
film|mengto|video-editing procedural-film media
illustration|mengto|illustration
dev|mengto|codex mac-development workflow"
# Name resolution order.
SOURCES="skills fundraising design marketing gstack mengto"
PAID_TABLE="$LIB_ROOT/scripts/paid-providers.tsv"

# Where the two third-party sources are read from. Each is checked once, and
# only by a call that reads it: the MengTo check runs git over the whole clone.
GSTACK_DIR="" GSTACK_FROM=""
resolve_gstack() {
  [ -z "$GSTACK_FROM" ] || return 0
  GSTACK_DIR="${SS_GSTACK_DIR:-$(gstack_default_dir)}"
  case "$(gstack_install_state "$GSTACK_DIR")" in
    real)   GSTACK_FROM=clone ;;
    vendor) GSTACK_FROM=vendor ;;
    *)      GSTACK_DIR="$ROOT/vendor/gstack" GSTACK_FROM=vendor ;;
  esac
  [ -d "$GSTACK_DIR" ] || GSTACK_FROM=missing
}

MENGTO_TREE="" MENGTO_FROM=""
resolve_mengto() {
  local dir
  [ -z "$MENGTO_FROM" ] || return 0
  dir="$(mengto_clone_dir)"
  if mengto_clone_vetted "$dir"; then
    MENGTO_FROM=clone
  else
    case "$(mengto_install_state "$dir")" in
      absent|vendor) MENGTO_FROM=vendor ;;
      *)             MENGTO_FROM="vendor (clone not vetted)" ;;
    esac
    dir="$ROOT/vendor/mengto-skills"
  fi
  MENGTO_TREE="$dir/agent-skills"
  # -L: a symlinked tree could point anywhere.
  if [ -L "$MENGTO_TREE" ] || [ ! -d "$MENGTO_TREE" ]; then MENGTO_TREE="" MENGTO_FROM=missing; fi
}

# resolve <source> — call it in this shell, before any $(...) or pipe that reads
# the source: a subshell would forget the answer.
resolve() {
  case "$1" in
    gstack) resolve_gstack ;;
    mengto) resolve_mengto ;;
  esac
}

# one_level <dir> <depth> — the SKILL.md files exactly <depth> levels down.
# -type f and no -L: symlinked files and directories are never followed (-H
# follows <dir> itself, so a symlinked gstack install still reads). find names
# what it cannot read on stderr; the rest still lists.
one_level() {
  [ -n "$1" ] && [ -d "$1" ] || return 0
  find -H "$1" -mindepth "$2" -maxdepth "$2" -name SKILL.md -type f -print0 |
    line_safe_paths "$1" "$1" | LC_ALL=C sort || true
}

# source_files <source> — every SKILL.md in one source, sorted.
source_files() {
  case "$1" in
    skills)    one_level "$ROOT/skills" 2 ;;
    design)    one_level "$ROOT/design-skills" 2 ;;
    fundraising) one_level "$ROOT/fundraising-skills" 2 ;;
    marketing) marketing_skill_files "$ROOT/marketing-skills" || true ;;
    gstack)    one_level "$GSTACK_DIR" 2 ;;
    mengto)    one_level "$MENGTO_TREE" 3 ;;
  esac
}

# source_label <source> — what --list and a pack header report.
source_label() {
  case "$1" in
    gstack) echo "$GSTACK_FROM" ;;
    mengto) echo "$MENGTO_FROM" ;;
    skills) if [ -d "$ROOT/skills" ]; then echo repo; else echo missing; fi ;;
    *)      if [ -d "$ROOT/$1-skills" ]; then echo repo; else echo missing; fi ;;
  esac
}

# pack_files <source> <selector>
pack_files() {
  local source="$1" selector=" $2 " f name category
  case "$source" in
    marketing)
      source_files marketing | while IFS= read -r f; do
        category="$(pack_category_for_path "$f" "$ROOT/marketing-skills")"
        case "$selector" in *" $category "*) printf '%s\n' "$f" ;; esac
      done ;;
    skills)
      source_files skills | skill_names_from_files | while IFS=$'\t' read -r f name; do
        case "$selector" in *" $name "*) printf '%s\n' "$f" ;; esac
      done ;;
    mengto)
      source_files mengto | while IFS= read -r f; do
        category="${f%/*/SKILL.md}"
        case "$selector" in *" ${category##*/} "*) printf '%s\n' "$f" ;; esac
      done ;;
    *) source_files "$source" ;;
  esac
}

count_lines() { awk 'NF { n++ } END { print n + 0 }'; }

if [ "$LIST" -eq 1 ]; then
  while IFS='|' read -r pack source selector; do
    resolve "$source"
    printf '%-20s %3s skills  source: %s\n' "$pack" \
      "$(pack_files "$source" "$selector" | count_lines)" "$(source_label "$source")"
  done <<<"$PACKS"
  exit 0
fi

# A pack: a count header, then name and a short description per skill. No
# paths (a skill loads by name) and descriptions are cut to 80 characters: the
# full marketing index was 66KB, which the harness truncates.
while IFS='|' read -r pack source selector; do
  [ "$pack" = "$TARGET" ] || continue
  resolve "$source"
  files="$(pack_files "$source" "$selector")"
  printf 'PACK %s: %s skills. Load one with /superskills <skill-name>.\n' \
    "$TARGET" "$(printf '%s\n' "$files" | count_lines)"
  case "$source" in gstack|mengto) echo "source: $(source_label "$source")" ;; esac
  [ -n "$files" ] || exit 0
  printf '%s\n' "$files" | skill_names_from_files | while IFS=$'\t' read -r f name; do
    desc="$(skill_desc_from "$f")"
    paid="$(paid_providers_in "$f" "$PAID_TABLE")"
    printf '%s\t%s%s\n' "$name" "${desc:0:80}" "${paid:+  [paid: $paid]}"
  done
  exit 0
done <<<"$PACKS"

# A skill name, by frontmatter name or directory. A name is never used as a path.
case "$TARGET" in
  */*|*..*) echo "not a skill or pack name: $TARGET" >&2; exit 1 ;;
esac
hits=()
hit_sources=()
for source in $SOURCES; do
  resolve "$source"
  while IFS=$'\t' read -r f name; do
    [ -n "$f" ] || continue
    dir="${f%/SKILL.md}"
    if [ "$name" = "$TARGET" ] || [ "${dir##*/}" = "$TARGET" ]; then
      hits+=("$f")
      hit_sources+=("$source")
    fi
  done < <(source_files "$source" | skill_names_from_files)
done
if [ ${#hits[@]} -eq 0 ]; then
  packs="$(printf '%s\n' "$PACKS" | cut -d'|' -f1 | tr '\n' ' ')"
  echo "no skill or pack named '$TARGET'. Packs: ${packs% }. Try --list." >&2
  exit 1
fi
# Worked out before the text so the header can count it: only the last N lines
# are superskills' own, whatever the text says. It comes from this checkout's
# table.
block="$(paid_local_block "${hits[0]}" "$PAID_TABLE")"
# A header line is one line: a path's control characters print as "?".
echo "SKILL: ${hits[0]//[[:cntrl:]]/?}"
if [ "${hit_sources[0]}" = mengto ]; then echo "source: $MENGTO_FROM"; fi
for ((i = 1; i < ${#hits[@]}; i++)); do echo "also in: ${hits[$i]//[[:cntrl:]]/?} (not loaded)"; done
if [ -n "$block" ]; then echo "local options: $(printf '%s\n' "$block" | count_lines)"; fi
echo
cat "${hits[0]}"
# The blank line needs one more newline after an unterminated file.
if [ -n "$block" ]; then
  [ -z "$(tail -c 1 "${hits[0]}")" ] || echo
  printf '\n%s\n' "$block"
fi
