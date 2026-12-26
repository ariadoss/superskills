#!/usr/bin/env bash
# sync-mengto-skills.sh — deliberately refresh vendor/mengto-skills, a text-only
# snapshot of MengTo/Skills, to a chosen commit or tag.
#
# Upstream is third-party data: nothing in it is run, sourced or installed. The
# whole tree at that commit goes through the vet gate
# (scripts/lib/vet-gate-lib.sh), diffed against vendor/mengto-skills/VETTED. A
# hold changes nothing here and keeps the tree for /vet-skill. On a pass, only
# agent-skills/**/*.{md,yaml,yml}, LICENSE and README.md are copied, by blob,
# from the clone the gate scanned.
#
# Usage: scripts/sync-mengto-skills.sh --rev <sha|tag|HEAD> [--repo-url <url>]
#        [--accept-findings <sha>]   accept a reviewed hold of exactly that commit
# Exit: 0 synced, 1 held or failed, 2 usage.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
# shellcheck source=lib/vendor-sync-lib.sh
source "$REPO_ROOT/scripts/lib/vendor-sync-lib.sh"
VENDOR="$REPO_ROOT/vendor/mengto-skills"
NAME="mengto-skills-sync"
REPO_URL="https://github.com/MengTo/Skills"
REV=""
ACCEPT=""

die() { echo "error: $*" >&2; exit 1; }
usage() {
  echo "error: $*" >&2
  echo "usage: sync-mengto-skills.sh --rev <sha|tag|HEAD> [--repo-url <url>] [--accept-findings <sha>]" >&2
  exit 2
}

while [ $# -gt 0 ]; do
  case "$1" in
    --rev|--repo-url|--accept-findings)
      { [ $# -ge 2 ] && [ -n "$2" ]; } || usage "$1 needs a value"
      case "$1" in
        --rev) REV="$2" ;;
        --repo-url) REPO_URL="$2" ;;
        --accept-findings)
          [[ "$2" =~ ^[0-9a-f]{40}$ ]] || usage "--accept-findings takes the 40-hex commit that was reviewed"
          ACCEPT="$2" ;;
      esac
      shift 2 ;;
    *) usage "unknown flag: $1" ;;
  esac
done
[ -n "$REV" ] || usage "a --rev is required: upgrades are deliberate"
vet_gate_is_rev "$REV" || usage "--rev is not a commit or tag: $REV"

DIRTY="$(vet_gate_git -C "$REPO_ROOT" status --porcelain -- vendor/mengto-skills)" \
  || die "cannot check vendor/mengto-skills for uncommitted changes"
[ -z "$DIRTY" ] || die "vendor/mengto-skills has uncommitted changes; commit or stash them first"

# Only the flag accepts a hold, never a value left in the environment.
export SS_VET_ACCEPT="$ACCEPT"

vendor_sync_begin "$NAME" || die "another sync is running; nothing changed"
WORK="$(mktemp -d "${TMPDIR:-/tmp}/mengto-sync.XXXXXX")"
vendor_sync_cleanup_add "$WORK"

# vet_gate_record_* keep a commit in $SS_VETTED_DIR/<name>; VETTED is one.
BASE="$(SS_VETTED_DIR="$VENDOR" vet_gate_record_get VETTED)" || BASE="-"

rc=0
vet_gate_promote "$NAME" "$REPO_URL" "$WORK/tree" "$BASE" "$REV" || rc=$?
[ "$rc" -le 1 ] || die "could not get $REV from $REPO_URL"
HEAD_SHA="$(vet_gate_report_head "$(vet_gate_report_path "$NAME")")" || die "the gate reported no commit"
vendor_sync_accept_ok "$ACCEPT" "$HEAD_SHA" \
  || usage "--accept-findings $ACCEPT is not the scanned commit $HEAD_SHA"
[ "$rc" -eq 0 ] || die "held at $HEAD_SHA; vendor/mengto-skills is unchanged"

tree_git() { vet_gate_git -C "$VET_GATE_STAGED" "$@"; }

is_selected() {
  case "$1" in
    LICENSE|README.md|agent-skills/*.md|agent-skills/*.yaml|agent-skills/*.yml) return 0 ;;
    *) return 1 ;;
  esac
}

# Built beside the vendor dir so the swap is a rename. One level down, because
# mktemp makes owner-only directories.
mkdir -p "$(dirname "$VENDOR")"
BUILD="$(mktemp -d "$(dirname "$VENDOR")/.mengto-sync.XXXXXX")"
vendor_sync_cleanup_add "$BUILD"
OUT="$BUILD/tree"
mkdir "$OUT"
vendor_sync_copy "$VET_GATE_STAGED" "$HEAD_SHA" "$OUT" is_selected skip

[ -d "$OUT/agent-skills" ] || die "upstream layout changed: no text files under agent-skills/"
{ [ -f "$OUT/LICENSE" ] && [ "$(head -n 1 "$OUT/LICENSE")" = "MIT License" ]; } \
  || die "upstream LICENSE is missing or no longer MIT"
STRAY="$(find "$OUT" ! -type d ! \( -type f \( -name '*.md' -o -name '*.yaml' -o -name '*.yml' -o -path "$OUT/LICENSE" \) \))"
[ -z "$STRAY" ] || die "a file that is not text landed in the snapshot: $STRAY"

DATE="$(tree_git log -1 --format=%ad --date=short "$HEAD_SHA")"
cat > "$OUT/UPSTREAM" <<META
Repo: $REPO_URL
Commit: $HEAD_SHA
Date: $DATE
License: MIT
META
vendor_sync_pin "$OUT" "$HEAD_SHA"

rm -rf "$VENDOR"
mv "$OUT" "$VENDOR"
echo "==> vendored $(find "$VENDOR/agent-skills" -name SKILL.md | wc -l | tr -d ' ') skills at $HEAD_SHA"
echo "next, deliberately: ./tests/run.sh, then commit vendor/mengto-skills on its own"
