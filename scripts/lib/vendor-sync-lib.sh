#!/usr/bin/env bash
# vendor-sync-lib.sh: what the maintainer syncs into vendor/ share. It sources
# vet-gate-lib.sh, so a sync script sources this one file.
#
#   vendor_sync_begin <name>                lock, and clean up on exit
#   vendor_sync_cleanup_add <path>...       paths that cleanup removes
#   vendor_sync_stage <vendor> <label>      an empty $VENDOR_SYNC_OUT to build in
#   vendor_sync_accept_ok <accept> <head>   0 for no --accept-findings, or the scanned head
#   vendor_sync_copy <repo> <sha> <out> <select_fn> <keep|skip>
#   vendor_sync_pin <out> <sha>             write <out>/VETTED
#   vendor_sync_build <vendor> <label> <repo> <sha> <select_fn> <keep|skip>   stage, then copy
#   vendor_sync_publish <vendor> <sha>      pin $VENDOR_SYNC_OUT and swap it in

# shellcheck source=vet-gate-lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/vet-gate-lib.sh"

VENDOR_SYNC_NAME=""
VENDOR_SYNC_PATHS=()
VENDOR_SYNC_COUNT=0
VENDOR_SYNC_OUT=""

vendor_sync_cleanup_add() { VENDOR_SYNC_PATHS+=("$@"); }

_vendor_sync_cleanup() {
    rm -rf ${VENDOR_SYNC_PATHS[@]+"${VENDOR_SYNC_PATHS[@]}"} ${VET_GATE_STAGED:+"$VET_GATE_STAGED"}
    vet_gate_unlock "$VENDOR_SYNC_NAME"
}

# vendor_sync_begin <name> → 0 holding the lock, with the exit traps set; 1 when
# another run holds it.
vendor_sync_begin() {
    VENDOR_SYNC_NAME="$1"
    # Cleanup removes this, so never one inherited from the environment.
    VET_GATE_STAGED=""
    vet_gate_lock "$1" || return 1
    trap _vendor_sync_cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM HUP
}

# vendor_sync_stage <vendor> <label> → sets $VENDOR_SYNC_OUT to a new empty dir
# to build the snapshot in, removed on exit. It is beside <vendor> so the swap is
# a rename, and one level down because mktemp makes owner-only directories.
# Call it directly: in $(...) the cleanup registration is lost.
vendor_sync_stage() {
    local parent build
    parent="$(dirname "$1")"
    mkdir -p "$parent" && build="$(mktemp -d "$parent/.$2-sync.XXXXXX")" || return 1
    vendor_sync_cleanup_add "$build"
    VENDOR_SYNC_OUT="$build/tree"
    mkdir "$VENDOR_SYNC_OUT"
}

# vendor_sync_build <vendor> <label> <repo> <sha> <select_fn> <keep|skip>
# Call it directly, like vendor_sync_stage.
vendor_sync_build() {
    vendor_sync_stage "$1" "$2" && vendor_sync_copy "$3" "$4" "$VENDOR_SYNC_OUT" "$5" "$6"
}

# vendor_sync_publish <vendor> <sha> — call once the built tree has passed the
# caller's own checks.
vendor_sync_publish() {
    vendor_sync_pin "$VENDOR_SYNC_OUT" "$2" && rm -rf "$1" && mv "$VENDOR_SYNC_OUT" "$1"
}

vendor_sync_accept_ok() { [ -z "$1" ] || [ "$1" = "$2" ]; }

_vendor_sync_fail() { echo "error: $*" >&2; return 1; }

# vendor_sync_copy <repo> <sha> <out> <select_fn> <keep|skip>
# Writes the files of commit <sha> that <select_fn> <path> accepts into <out>,
# from their blobs: a checkout or `git archive` would apply the tree's own
# attributes, and a link in a work tree could change what lands. Links are never
# written. The last argument says whether an executable is kept (with its bit)
# or skipped. Sets VENDOR_SYNC_COUNT. → 0, 1 for a tree that cannot be copied
# safely, 2 for a bad policy. Replace refs are ignored, as the gate ignores them.
vendor_sync_copy() {
    local repo="$1" sha="$2" out="$3" select_fn="$4" exec_policy="$5"
    local list entry meta path
    VENDOR_SYNC_COUNT=0
    case "$exec_policy" in
        keep|skip) ;;
        *) echo "error: exec policy must be keep or skip, not $exec_policy" >&2; return 2 ;;
    esac
    list="$(mktemp "${TMPDIR:-/tmp}/vendor-sync.XXXXXX")" || return 1
    vendor_sync_cleanup_add "$list"
    vet_gate_git --no-replace-objects -C "$repo" ls-tree -r -z --full-tree "$sha" > "$list" \
        || { _vendor_sync_fail "cannot list $sha"; return 1; }
    while IFS= read -r -d '' entry; do
        meta="${entry%%$'\t'*}"
        path="${entry#*$'\t'}"
        "$select_fn" "$path" || continue
        case "/$path/" in
            *//*|*/./*|*/../*|*/.[gG][iI][tT]/*) _vendor_sync_fail "unsafe path upstream: $path"; return 1 ;;
        esac
        case "$meta" in
            "100644 blob "*) ;;
            "100755 blob "*)
                if [ "$exec_policy" = skip ]; then echo "  [skip] executable: $path"; continue; fi ;;
            *) echo "  [skip] not a regular file: $path"; continue ;;
        esac
        [ ! -e "$out/$path" ] || { _vendor_sync_fail "two upstream paths land on one file: $path"; return 1; }
        mkdir -p "$out/$(dirname "$path")" || return 1
        vet_gate_git --no-replace-objects -C "$repo" cat-file blob "${meta##* }" > "$out/$path" || return 1
        case "$meta" in "100755 "*) chmod +x "$out/$path" || return 1 ;; esac
        VENDOR_SYNC_COUNT=$((VENDOR_SYNC_COUNT + 1))
    done < "$list"
    rm -f "$list"
}

# vendor_sync_pin <out> <sha> → 0, or 1. An upstream file or folder of that name,
# in any case, would take the pin's place or swallow it.
vendor_sync_pin() {
    [ -z "$(find "$1" -mindepth 1 -maxdepth 1 -iname VETTED)" ] \
        || { _vendor_sync_fail "upstream ships a VETTED of its own; nothing pinned"; return 1; }
    SS_VETTED_DIR="$1" vet_gate_record_set VETTED "$2"
}
