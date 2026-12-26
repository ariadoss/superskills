#!/usr/bin/env bash
# Refresh vendor/gstack/ from a gstack git checkout.
#
# gstack (github.com/garrytan/gstack) is installed at runtime by ./setup into
# ~/.claude/skills/gstack. This repo keeps a markdown-only snapshot of its skill
# definitions in vendor/gstack/ so the skills stay readable (and the docs stay
# accurate) even if the upstream disappears. The snapshot is the instruction
# content only — SKILL.md files plus the sections/, specialists/, templates/,
# references/ and checklist markdown those bodies load at runtime, VERSION,
# CLAUDE.md, docs/*.md, and gstack's own `setup` script (this repo's ./setup
# runs it from the vendor copy when the upstream clone fails). Other code,
# build output, scripts and node_modules are never vendored.
#
# The checkout is third-party data: nothing in it is run. Its whole tree at HEAD
# goes through the vet gate (scripts/lib/vet-gate-lib.sh) before anything is
# written, diffed against <vendor>/VETTED. A hold leaves the snapshot unchanged.
# On a pass the files are copied by blob from the scanned commit, which is then
# pinned in <vendor>/VETTED.
#
# Run this whenever the live install moves ahead of the snapshot, before
# bumping VERSION. Syncing is an explicit maintainer step; setup never touches
# the source tree.
#
# Usage: scripts/sync-gstack.sh [--upstream <path>] [--vendor <path>] [--basic-review <path>]
#                               [--accept-findings <sha>]
#   --upstream  gstack git checkout (default: $GSTACK_HOME or ~/.claude/skills/gstack)
#   --vendor    snapshot directory  (default: <repo>/vendor/gstack)
#   --basic-review  where /basic-review's copy of review/checklist.md goes
#               (default: skills/basic-review/checklist.md, only when --vendor is
#               the default, so a test snapshot never overwrites the real copy)
#   --accept-findings  accept a hold of exactly that commit, after reading its
#               report with /vet-skill
# Exit: 0 synced, 1 held or failed, 2 usage.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
# shellcheck source=lib/vendor-sync-lib.sh
source "$SCRIPT_DIR/lib/vendor-sync-lib.sh"
NAME="gstack-vendor"
ACCEPT=""

UPSTREAM="${GSTACK_HOME:-$HOME/.claude/skills/gstack}"
VENDOR="$REPO_ROOT/vendor/gstack"
DEFAULT_VENDOR="$VENDOR"
BASIC_REVIEW=""

die() { echo "error: $*" >&2; exit 1; }
usage() { echo "error: $*" >&2; exit 2; }

while [ $# -gt 0 ]; do
    case "$1" in
        --upstream) UPSTREAM="$2"; shift 2 ;;
        --vendor)   VENDOR="$2";   shift 2 ;;
        --basic-review) BASIC_REVIEW="$2"; shift 2 ;;
        --accept-findings)
            { [ $# -ge 2 ] && [ -n "$2" ]; } || usage "--accept-findings needs a value"
            [[ "$2" =~ ^[0-9a-f]{40}$ ]] || usage "--accept-findings takes the 40-hex commit that was reviewed"
            ACCEPT="$2"; shift 2 ;;
        *) usage "unknown argument: $1" ;;
    esac
done

if ! git -C "$UPSTREAM" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "error: $UPSTREAM is not a git checkout of gstack." >&2
    echo "       git clone https://github.com/garrytan/gstack.git ~/.claude/skills/gstack" >&2
    exit 1
fi

# Only the flag accepts a hold, never a value left in the environment.
export SS_VET_ACCEPT="$ACCEPT"

vendor_sync_begin "$NAME" || die "another sync is running; nothing changed"

# vet_gate_record_* keep a commit in $SS_VETTED_DIR/<name>; VETTED is one.
BASE="$(SS_VETTED_DIR="$VENDOR" vet_gate_record_get VETTED)" || BASE="-"
vet_gate_fetch_base "$UPSTREAM" "$BASE"

report="$(vet_gate_report_path "$NAME")"
rc=0
vet_gate_check "$NAME" "$UPSTREAM" "$BASE" "$report" || rc=$?
HEAD_SHA="$(vet_gate_report_head "$report")" \
    || die "the gate scanned no commit (does $UPSTREAM have one?); vendor/gstack left unchanged"
vendor_sync_accept_ok "$ACCEPT" "$HEAD_SHA" \
    || usage "--accept-findings $ACCEPT is not the scanned commit $HEAD_SHA"
if [ "$rc" -ne 0 ]; then
    # Accepting cannot override a base the gate could not read.
    if [ "$BASE" != "-" ] && ! vet_gate_git --no-replace-objects -C "$UPSTREAM" cat-file -e "$BASE^{commit}" 2>/dev/null; then
        die "held at $HEAD_SHA; vendor/gstack is unchanged.
       The vetted base $BASE is not in $UPSTREAM.
       Run: git -C $UPSTREAM fetch origin $BASE
       If upstream no longer has it, remove $VENDOR/VETTED: the next run scans the whole tree."
    fi
    die "held at $HEAD_SHA; vendor/gstack is unchanged.
       Read $report with /vet-skill, then re-run with --accept-findings $HEAD_SHA"
fi

# Every read below names the scanned commit, and ignores replace refs as the
# gate does: HEAD may have moved, and a replaced blob was never scanned.
upstream_git() { vet_gate_git --no-replace-objects -C "$UPSTREAM" "$@"; }

# Tracked markdown that belongs to a skill directory (any top-level dir that
# has a SKILL.md), plus docs/*.md, VERSION and CLAUDE.md. Tracked-only, so
# local scratch files in the install never leak into the snapshot.
skill_dirs="$(upstream_git ls-tree -r --name-only "$HEAD_SHA" | grep -E '^[^/]+/SKILL\.md$' | cut -d/ -f1 | sort -u)" \
    || die "no skills found in $UPSTREAM (no <dir>/SKILL.md at HEAD); vendor/gstack left unchanged."

is_skill_dir() {
    printf '%s\n' "$skill_dirs" | grep -qx "$1"
}

is_selected() {
    case "$1" in
        VERSION|CLAUDE.md|SKILL.md|setup|docs/*.md) return 0 ;;
        *.md) is_skill_dir "${1%%/*}" ;;
        *) return 1 ;;
    esac
}

# Built beside the vendor dir so the swap is a rename. One level down, because
# mktemp makes owner-only directories.
mkdir -p "$(dirname "$VENDOR")"
BUILD="$(mktemp -d "$(dirname "$VENDOR")/.gstack-sync.XXXXXX")"
vendor_sync_cleanup_add "$BUILD"
OUT="$BUILD/tree"
mkdir "$OUT"
vendor_sync_copy "$UPSTREAM" "$HEAD_SHA" "$OUT" is_selected keep
count_files="$VENDOR_SYNC_COUNT"
vendor_sync_pin "$OUT" "$HEAD_SHA"

rm -rf "$VENDOR"
mv "$OUT" "$VENDOR"

version="$(cat "$VENDOR/VERSION" 2>/dev/null || echo unknown)"

# /basic-review ships its own copy of gstack's review checklist so it works
# where gstack is not installed. It is regenerated here, never edited by hand;
# tests/basic-review.bats fails if it drifts from the snapshot.
[ -z "$BASIC_REVIEW" ] && [ "$VENDOR" = "$DEFAULT_VENDOR" ] && BASIC_REVIEW="$REPO_ROOT/skills/basic-review/checklist.md"
if [ -n "$BASIC_REVIEW" ] && [ -f "$VENDOR/review/checklist.md" ]; then
    # An `a && b` list is exempt from `set -e`, so a failed write must be caught
    # explicitly or the run reports success over a stale checklist.
    # mktemp, like the installer: an exclusive new file, never a fixed name that a
    # leftover or planted path could occupy. A missing target dir fails right here.
    checklist_tmp="$(mktemp "$BASIC_REVIEW.XXXXXX" 2>/dev/null)" || {
        echo "sync-gstack: could not write $BASIC_REVIEW" >&2
        exit 1
    }
    if ! {
        echo "<!-- Vendored from garrytan/gstack review/checklist.md (MIT, Copyright (c) 2026 Garry Tan),"
        echo "     gstack $version. Refreshed by scripts/sync-gstack.sh; do not edit here."
        echo "-->"
        echo
        cat "$VENDOR/review/checklist.md"
    } 2>/dev/null > "$checklist_tmp" || ! chmod 644 "$checklist_tmp" || ! mv "$checklist_tmp" "$BASIC_REVIEW"; then
        rm -f "$checklist_tmp" 2>/dev/null
        echo "sync-gstack: could not write $BASIC_REVIEW" >&2
        exit 1
    fi
fi
count="$(printf '%s\n' "$skill_dirs" | grep -c .)"
echo "vendor/gstack synced to gstack $version ($count skills, $count_files files)"
