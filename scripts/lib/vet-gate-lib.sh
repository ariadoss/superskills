#!/usr/bin/env bash
# vet-gate-lib.sh: the one place third-party trees are cloned and vetted.
# Callers (gstack-install-lib, mengto-install-lib, sync-*.sh) never clone or
# scan on their own. Dirs, URLs and the `log` sink are parameters.
#
#   vet_gate_promote <name> <url> <dir> <base|-> [rev]   clone, gate, then $VET_GATE_STAGED
#   vet_gate_lock <name> / vet_gate_unlock <name>  hold across the caller's swap
#   vet_gate_check <name> <repo> <base|-> <report> [prefix...]
#   vet_gate_install <name> <dir> [keep|vendor]   move $VET_GATE_STAGED in and record it
#   vet_gate_swap_in|commit|rollback   the same, with a check in between
#   vet_gate_copy_vendor <vendor> <dir> <marker>   the fallback: a marked copy
#   vet_gate_hold_get|set|clear <name>, vet_gate_accept_for <name>
#
# Nothing unvetted is ever put inside a tool's skills directory, where it would
# load as a skill: staging and held trees live in the state directory.
#
# Environment: SS_VETTED_DIR (records and reports), SS_VET_STATE_DIR (staging,
# held trees and locks; default ~/.superskills), SS_VET_ACCEPT (a 40-hex head
# whose hold the user accepts), VET_GATE_CLONE_ATTEMPTS, VET_GATE_CLONE_BACKOFF.

# The gate and scanner come from the tree holding this file, never from the
# environment: an inherited value could point at a gate that passes everything.
VET_GATE_ROOT="$(CDPATH='' cd -- "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"

# Callers may define log(); default to stdout so the library works standalone.
if ! declare -F log >/dev/null 2>&1; then
    log() { echo "$@"; }
fi

_vet_root() {
    if [ -n "${BATS_TEST_TMPDIR:-}" ] && [ -n "${VET_GATE_TEST_ROOT:-}" ]; then
        printf '%s' "$VET_GATE_TEST_ROOT"
    else
        printf '%s' "$VET_GATE_ROOT"
    fi
}

_vet_dir() { printf '%s' "${SS_VETTED_DIR:-$HOME/.superskills/vetted}"; }

_vet_state() { printf '%s' "${SS_VET_STATE_DIR:-$HOME/.superskills}"; }

_vet_is_sha() { [[ "$1" =~ ^[0-9a-f]{40}$ ]]; }

# git that runs nothing from a third-party tree and ignores the GIT_DIR and
# friends a hook (post-merge runs ./setup) may have exported. Pathspec settings
# go too: they are not local-env vars, and would turn ':(top)' into a file name
# that matches nothing. LFS stays off: a smudge would install content the gate
# never saw.
_vet_git() (
    # shellcheck disable=SC2046  # one variable name per word
    unset $(git rev-parse --local-env-vars) GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS \
        GIT_NOGLOB_PATHSPECS GIT_ICASE_PATHSPECS
    export GIT_LFS_SKIP_SMUDGE=1
    exec git -c core.hooksPath=/dev/null -c filter.lfs.smudge=cat -c filter.lfs.process= \
        -c filter.lfs.required=false "$@"
)

# One clone attempt. The checkout is separate so the tree's own .gitattributes
# cannot convert it: the installed bytes must be the blobs the gate scans.
# (working-tree-encoding is "!": git dies on "-working-tree-encoding".)
_vet_clone_once() {
    local url="$1" dest="$2"
    _vet_git clone --depth 1 --single-branch --no-tags --no-checkout --quiet -- "$url" "$dest" || return 1
    if mkdir -p "$dest/.git/info" \
        && echo '* -text -eol -filter -diff -merge -ident !working-tree-encoding' > "$dest/.git/info/attributes" \
        && _vet_git -C "$dest" reset --hard --quiet HEAD; then
        return 0
    fi
    rm -rf "$dest"  # the clone succeeded, so everything in it is ours
    return 1
}

# vet_gate_clone <url> <dest> → 0, or 1 after every attempt failed. <dest> must
# be absent or empty; a directory with content is never deleted.
vet_gate_clone() {
    local url="$1" dest="$2" i
    local attempts="${VET_GATE_CLONE_ATTEMPTS:-3}" backoff="${VET_GATE_CLONE_BACKOFF:-2}"
    for ((i = 1; i <= attempts; i++)); do
        if _vet_clone_once "$url" "$dest" 2>/dev/null; then
            return 0
        fi
        log "  [warn] clone of $url failed (attempt $i/$attempts)"
        if [ "$i" -lt "$attempts" ]; then sleep "$backoff"; fi
    done
    return 1
}

# vet_gate_git <args...> — the hardened git, for reading a cloned tree.
vet_gate_git() { _vet_git "$@"; }

# vet_gate_has_local_work <tree> [base] [all-ignored] → 0 when deleting <tree>
# would lose something: a changed or untracked file, a commit that is on no remote
# and is not <base>, or a tree git cannot read.
# An ignored file is build output, and does not count, only when a .gitignore in
# the tree names it: the user's global excludes and .git/info/exclude hide nothing
# here. .env files outside node_modules count even then. all-ignored, for a tree
# where nothing is built, counts every ignored file but .DS_Store.
# Git is pointed at <tree>'s own repository. Left to search, it would answer for
# one further up when <tree>'s is damaged.
vet_gate_has_local_work() {
    local tree="$1" base="${2:-}" ignored="${3:-}" out
    local own=(--git-dir="$tree/.git" --work-tree="$tree" -c core.fsmonitor=false --no-optional-locks)
    local all=':(top)' finder=':(top,exclude,glob)**/.DS_Store'
    [ -e "$tree/.git" ] || return 0
    out="$(vet_gate_git "${own[@]}" status --porcelain --untracked-files=normal \
        --ignore-submodules=none 2>/dev/null)" || return 0
    [ -z "$out" ] || return 0
    if [ "$ignored" = all-ignored ]; then
        out="$(vet_gate_git "${own[@]}" ls-files --others -- "$all" "$finder" 2>/dev/null)" || return 0
    else
        out="$(vet_gate_git "${own[@]}" ls-files --others --exclude-per-directory=.gitignore \
            -- "$all" "$finder" 2>/dev/null)" || return 0
        [ -z "$out" ] || return 0
        out="$(vet_gate_git "${own[@]}" ls-files --others -- ':(top,glob)**/.env' ':(top,glob)**/.env.*' \
            ':(top,exclude,glob)**/node_modules/**' 2>/dev/null)" || return 0
    fi
    [ -z "$out" ] || return 0
    vet_gate_git "${own[@]}" cat-file -e "$base^{commit}" 2>/dev/null || base=""
    out="$(vet_gate_git "${own[@]}" rev-list -n 1 --all --not --remotes ${base:+"$base"} 2>/dev/null)" || return 0
    [ -n "$out" ]
}

# vet_gate_is_rev <rev> → 0 for HEAD, a commit or a tag name.
vet_gate_is_rev() {
    [ "$1" = HEAD ] || _vet_is_sha "$1" \
        || { [[ "$1" != -* ]] && _vet_git check-ref-format "refs/tags/$1"; }
}

# vet_gate_checkout <repo> <sha|tag|HEAD> → 0, or 1. Moves a clone to that rev
# at depth 1; the clone's attributes file still keeps the bytes as committed.
vet_gate_checkout() {
    local repo="$1" rev="$2" ref
    [ "$rev" = HEAD ] && return 0
    if ! vet_gate_is_rev "$rev"; then
        log "  [error] not a commit or tag: $rev"
        return 1
    fi
    if _vet_is_sha "$rev"; then ref="$rev"; else ref="refs/tags/$rev"; fi
    if _vet_git -C "$repo" fetch --depth 1 --no-tags --quiet origin "$ref" 2>/dev/null \
        && _vet_git -C "$repo" checkout --quiet --force --detach 'FETCH_HEAD^{commit}' \
        && { ! _vet_is_sha "$rev" || [ "$(_vet_git -C "$repo" rev-parse HEAD)" = "$rev" ]; }; then
        return 0
    fi
    log "  [warn] could not check out $rev"
    return 1
}

# vet_gate_record_get <name> → prints the vetted commit, or 1 when there is none.
vet_gate_record_get() {
    local file sha
    file="$(_vet_dir)/$1"
    [ -f "$file" ] || return 1
    sha="$(head -n 1 "$file")"
    _vet_is_sha "$sha" || return 1
    printf '%s\n' "$sha"
}

# vet_gate_record_set <name> <sha> → 0, or 1 for a non-commit or a failed write.
vet_gate_record_set() {
    local file
    if ! _vet_is_sha "$2"; then
        log "  [error] refusing to record a non-commit for $1"
        return 1
    fi
    file="$(_vet_dir)/$1"
    mkdir -p "$(dirname "$file")" && printf '%s\n' "$2" > "$file.tmp.$$" && mv "$file.tmp.$$" "$file"
}

# vet_gate_fetch_base <repo> <sha|-> — make a shallow clone hold the base commit.
# Never fatal: the gate holds when the base is still missing.
vet_gate_fetch_base() {
    local repo="$1" sha="$2"
    _vet_is_sha "$sha" || return 0
    _vet_git -C "$repo" cat-file -e "$sha^{commit}" 2>/dev/null && return 0
    _vet_git -C "$repo" fetch --depth 1 --no-tags --quiet origin "$sha" 2>/dev/null || true
}

# Four lines from a gate report: verdict, head, counts, reasons.
_vet_report() {
    python3 -I -c '
import json, sys
sys.stdout.reconfigure(errors="backslashreplace")
d = json.load(open(sys.argv[1]))
counts = "%d changed files, %d findings" % (d["changed"], len(d["findings"]))
for value in (d["verdict"], d["head"], counts, "; ".join(d["reasons"])):
    print(" ".join(str(value).splitlines()))
' "$1" 2>/dev/null
}

# vet_gate_report_path <name> → where vet_gate_promote writes <name>'s report.
vet_gate_report_path() { printf '%s/reports/%s.json' "$(_vet_dir)" "$1"; }

# vet_gate_report_head <report> → prints the commit that was scanned, or 1.
# Install exactly this commit: the repo's HEAD may move after the scan.
vet_gate_report_head() {
    local head
    head="$(_vet_report "$1" | sed -n 2p)"
    _vet_is_sha "$head" || return 1
    printf '%s\n' "$head"
}

# vet_gate_check <name> <repo> <base|-> <report> [prefix...] → 0 pass, 1 hold.
# Passes only on exit 0 with a passing report for the repo's HEAD. The report
# is written per run and renamed into place, so no run reads another's.
vet_gate_check() {
    local name="$1" repo="$2" base="$3" report="$4" root prefix rc=0
    local verdict="" head="" counts="" reasons="" run_report=""
    local accept="${SS_VET_ACCEPT:-}"
    local -a args
    shift 4
    root="$(_vet_root)"
    args=(--repo "$repo" --base "$base" --scanner "$root/skills/vet-skill/tools/vet_scan.py")
    for prefix in "$@"; do args+=(--path "$prefix"); done
    if _vet_is_sha "$accept"; then
        args+=(--accept "$accept")
    elif [ -n "$accept" ]; then
        log "  [warn] ignoring SS_VET_ACCEPT: not a 40-hex commit"
    fi

    mkdir -p "$(dirname "$report")" && run_report="$(mktemp "$report.XXXXXX")" || run_report=""
    python3 -I "$root/scripts/vet_gate.py" "${args[@]}" > "$run_report" 2>/dev/null || rc=$?
    { read -r verdict; read -r head; read -r counts; read -r reasons; } < <(_vet_report "$run_report") || true
    if [ -n "$run_report" ]; then mv -f "$run_report" "$report"; fi

    if [ "$rc" -eq 0 ] && [ "$verdict" = pass ] && _vet_is_sha "$head" \
        && [ "$head" = "$(_vet_git -C "$repo" rev-parse HEAD 2>/dev/null)" ]; then
        log "  [ok] $name vetted: $counts"
        return 0
    fi
    log "  [hold] $name: ${reasons:-the gate gave no passing result (exit $rc)}; report at $report"
    return 1
}

_vet_lock_path() { printf '%s/locks/%s.lock' "$(_vet_state)" "$1"; }

# $$ is the same in this shell and its subshells, so it names one whole run.
_vet_lock_mine() { [ "$(cat "$(_vet_lock_path "$1")" 2>/dev/null)" = "$$" ]; }

# _vet_older <path> <minutes>
_vet_older() { [ -n "$(find "$1" -prune -mmin +"$2" 2>/dev/null)" ]; }

# Stale: its process is gone, or it is still empty after a minute (killed before
# writing). A live holder keeps it however long its run takes.
_vet_lock_stale() {
    local holder
    holder="$(cat "$1" 2>/dev/null)" || return 1
    if [ -z "$holder" ]; then _vet_older "$1" 1; else ! kill -0 "$holder" 2>/dev/null; fi
}

# vet_gate_lock_why <name> → why the last vet_gate_lock failed, for a message.
vet_gate_lock_why() {
    printf '%s\n' "${VET_GATE_LOCK_ERROR:-another run holds the lock $(_vet_lock_path "$1")}"
}

# vet_gate_lock <name> → 0 when this shell holds it, 1 when it cannot be had.
# VET_GATE_LOCK_ERROR says why when that is not another process holding it.
# A stale lock is replaced; the mkdir guard lets only one caller do that at a
# time.
vet_gate_lock() {
    local lock rc=1
    lock="$(_vet_lock_path "$1")"
    VET_GATE_LOCK_ERROR=""
    _vet_lock_mine "$1" && return 0
    if ! { mkdir -p "$(dirname "$lock")" 2>/dev/null && [ -w "$(dirname "$lock")" ]; }; then
        VET_GATE_LOCK_ERROR="cannot write $(dirname "$lock")"
        return 1
    fi
    (set -C; echo "$$" > "$lock") 2>/dev/null && return 0
    if _vet_older "$lock.break" 60; then rmdir "$lock.break" 2>/dev/null; fi
    mkdir "$lock.break" 2>/dev/null || return 1
    if _vet_lock_stale "$lock"; then
        rm -f "$lock"
        if (set -C; echo "$$" > "$lock") 2>/dev/null; then rc=0; fi
    fi
    rmdir "$lock.break"
    return "$rc"
}

# vet_gate_unlock <name> — release this shell's lock; another's is left alone.
vet_gate_unlock() {
    if _vet_lock_mine "$1"; then rm -f "$(_vet_lock_path "$1")"; fi
}

_vet_same_device() {
    python3 -I -c 'import os, sys; sys.exit(os.stat(sys.argv[1]).st_dev != os.stat(sys.argv[2]).st_dev)' "$1" "$2"
}

# Where a cross-device install is staged: on the install dir's device, hidden,
# and one level down so it cannot load as a skill.
_vet_copy_dir() { printf '%s/.vet-copy-%s' "$(dirname "$2")" "$1"; }

# _vet_drop_held <state> <name> — remove this name's held trees. The pattern is
# exact: <name>-vendor-<sha> belongs to another name.
_vet_drop_held() {
    local hex40='????????????????????????????????????????'
    # shellcheck disable=SC2086  # the pattern must glob
    rm -rf "$1/held/$2-"$hex40 "$1/held/$2-unknown"
}

# vet_gate_keep_held <name> <tree> <sha> — move a held tree to
# <state>/held/<name>-<sha>, replacing this name's older ones. Never fatal.
vet_gate_keep_held() {
    local state
    state="$(_vet_state)"
    mkdir -p "$state/held" && _vet_drop_held "$state" "$1"
    if mv "$2" "$state/held/$1-$3" 2>/dev/null; then
        log "  [hold] $1: held tree kept at $state/held/$1-$3"
    else
        log "  [warn] $1: could not keep the held tree at $state/held/$1-$3"
    fi
}

# vet_gate_drop_held <name> — after a pass: the unvetted tree has no reason to stay.
vet_gate_drop_held() { _vet_drop_held "$(_vet_state)" "$1"; }

# vet_gate_promote <name> <url> <dir> <base|-> [rev]
# [rev] (a commit or tag) is vetted instead of the branch tip.
#   0  the vetted tree is at $VET_GATE_STAGED; the caller moves it to <dir>.
#      It shares <dir>'s device, so that mv is a rename.
#   1  held; the tree is at <state>/held/<name>-<sha> (newest only, until a
#      pass) for /vet-skill
#   2  clone or staging failed
#   3  another process holds the lock; nothing was touched
# Call it directly: in $(...) or `run` the VET_GATE_STAGED setting is lost.
# Hold vet_gate_lock <name> first to keep other runs out until the swap is done.
vet_gate_promote() {
    local rc=0 copy
    # shellcheck disable=SC2034  # read by the caller
    VET_GATE_STAGED=""
    (_vet_promote "$@") || rc=$?
    if [ "$rc" -eq 0 ]; then
        copy="$(_vet_copy_dir "$1" "$3")/tree"
        if [ -d "$copy" ]; then
            # shellcheck disable=SC2034
            VET_GATE_STAGED="$copy"
        else
            # shellcheck disable=SC2034
            VET_GATE_STAGED="$(_vet_state)/staging/$1.vetted"
        fi
    fi
    return "$rc"
}

# Runs in its own subshell, so its traps never replace the caller's.
_vet_promote() {
    name="$1" url="$2" dir="$3" base="$4" rev="${5:-HEAD}"
    state="$(_vet_state)" owned="" staging="" partial=""
    out="$state/staging/$name.vetted" copy="$(_vet_copy_dir "$name" "$dir")"
    report="$(vet_gate_report_path "$name")"

    if ! _vet_lock_mine "$name"; then
        if ! vet_gate_lock "$name"; then
            log "  [warn] $name: ${VET_GATE_LOCK_ERROR:-another vet is running (lock $(_vet_lock_path "$name"))}; nothing changed"
            exit 3
        fi
        owned="$name"
    fi
    trap 'rm -rf ${staging:+"$staging"} ${partial:+"$partial"}; if [ -n "$owned" ]; then vet_gate_unlock "$owned"; fi' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM HUP

    mkdir -p "$state/staging" "$state/held" "$(dirname "$dir")" || exit 2
    rm -rf "$state/staging/$name".* "$copy"
    # The clone goes one level down: mktemp makes owner-only directories.
    staging="$(mktemp -d "$state/staging/$name.XXXXXX")" || exit 2
    tree="$staging/tree"
    vet_gate_clone "$url" "$tree" || exit 2
    vet_gate_checkout "$tree" "$rev" || exit 2
    vet_gate_fetch_base "$tree" "$base"

    sha="$(_vet_git -C "$tree" rev-parse HEAD 2>/dev/null)" || sha=""
    _vet_is_sha "$sha" || sha=unknown
    if vet_gate_check "$name" "$tree" "$base" "$report"; then
        if _vet_same_device "$state/staging" "$(dirname "$dir")"; then
            mv "$tree" "$out" || exit 2
        else
            # The one tree allowed beside <dir>: it has passed, and one level
            # down it cannot load as a skill.
            log "  [warn] $name: $state is on another device than $dir; copying the vetted tree across"
            partial="$copy"
            mkdir -p "$copy" && cp -Rp "$tree" "$copy/tree" || exit 2
            partial=""
        fi
        _vet_drop_held "$state" "$name"  # unvetted, no reason to stay
        exit 0
    fi

    vet_gate_keep_held "$name" "$tree" "$sha"
    exit 1
}

# Swapping the tree vet_gate_promote staged into <dir>. The old tree waits in
# the state directory (never beside <dir>) until the caller commits:
#   vet_gate_swap_in <name> <dir>  park <dir>, move the staged tree there
#   vet_gate_commit <name> [keep|vendor]  record its commit; drop the parked
#                                  tree, or keep it and say where it is
#   vet_gate_rollback <name> <dir> put the parked tree back
# VET_GATE_PREV is where the old tree was parked ("" when there was none).

# _vet_stamped_path <prefix> → <prefix>-<time>-<count>-<pid>: unused, also with a
# .part or .stranded on it, and sorting after every one made this second. A name
# used twice would let mv nest one tree inside another.
_vet_stamped_path() {
    local stem entry count next=0
    stem="$1-$(date +%Y%m%d%H%M%S)"
    for entry in "$stem"-*; do
        { [ -e "$entry" ] || [ -L "$entry" ]; } || continue
        count="${entry#"$stem"-}"
        count="${count%%-*}"
        if [[ "$count" =~ ^[0-9]{6}$ ]] && [ "$((10#$count))" -ge "$next" ]; then
            next=$((10#$count + 1))
        fi
    done
    printf '%s-%06d-%s\n' "$stem" "$next" "$$"
}

# vet_gate_swap_in <name> <dir> → 0, or 1 with <dir> as it was.
vet_gate_swap_in() {
    local name="$1" dir="$2"
    VET_GATE_PREV="" VET_GATE_PARKED=0
    if [ -e "$dir" ]; then
        VET_GATE_PREV="$(_vet_stamped_path "$(_vet_state)/prev/$name")"
        _vet_park "$name" "$dir" "$VET_GATE_PREV" || return 1
    fi
    if ! { mkdir -p "$(dirname "$dir")" && mv "$VET_GATE_STAGED" "$dir"; }; then
        vet_gate_rollback "$name" "$dir" || true
        return 1
    fi
    _vet_drop_copy_dir "$name" "$dir"
}

# The staging dir beside <dir>, empty once a tree from another device has left it.
_vet_drop_copy_dir() { rmdir "$(_vet_copy_dir "$1" "$2")" 2>/dev/null || true; }

# vet_gate_discard_staged <name> <dir> — a passed tree that will not be swapped in.
vet_gate_discard_staged() {
    rm -rf "$VET_GATE_STAGED"
    _vet_drop_copy_dir "$1" "$2"
}

# _vet_park <name> <dir> <prev> — move <dir> to <prev>. Across devices mv would
# copy, and an interrupted copy would sit at <prev> looking whole, so copy under
# .part and rename.
_vet_park() {
    local name="$1" dir="$2" prev="$3"
    mkdir -p "$(dirname "$prev")" || return 1
    if _vet_same_device "$(dirname "$dir")" "$(dirname "$prev")"; then
        mv "$dir" "$prev" || return 1
        VET_GATE_PARKED=1
    else
        cp -Rp "$dir" "$prev.part" && mv "$prev.part" "$prev" || { rm -rf "$prev.part"; return 1; }
        # Set first: rollback restores <dir> if removing it stops part way.
        VET_GATE_PARKED=1
        rm -rf "$dir" || { vet_gate_rollback "$name" "$dir" || true; return 1; }
    fi
}

# vet_gate_rollback <name> <dir> → 0, or 1 when the parked tree could not be put
# back (it stays at $VET_GATE_PREV, marked so no prune takes it). Never removes a
# <dir> that was not parked: a half-copied parked tree must not replace the real
# one.
vet_gate_rollback() {
    local name="$1" dir="$2"
    if [ -n "${VET_GATE_PREV:-}" ]; then rm -rf "$VET_GATE_PREV.part"; fi
    [ -n "${VET_GATE_PREV:-}" ] && { [ -e "$VET_GATE_PREV" ] || [ -L "$VET_GATE_PREV" ]; } || return 0
    if [ -e "$dir" ] || [ -L "$dir" ]; then
        [ "$VET_GATE_PARKED" = 1 ] || return 0
        rm -rf "$dir" || true
        # mv would nest the old tree inside what is left of <dir>, and succeed.
        if [ -e "$dir" ] || [ -L "$dir" ]; then
            log "  [warn] $name: could not clear $dir; the previous install is at $VET_GATE_PREV"
            _vet_mark_stranded "$name"
            return 1
        fi
    fi
    if ! mv "$VET_GATE_PREV" "$dir"; then
        log "  [warn] $name: the previous install is at $VET_GATE_PREV"
        _vet_mark_stranded "$name"
        return 1
    fi
}

# The parked tree could not go back, so it may be the only copy of the install.
_vet_mark_stranded() {
    { : > "$VET_GATE_PREV.stranded"; } 2>/dev/null \
        || log "  [warn] $1: could not mark $VET_GATE_PREV to be kept; move it somewhere safe before the next upgrade"
}

# Drop <name>'s parked trees that nothing would miss: all but the newest, unless
# one holds local work or was stranded by a failed rollback. Which source parked
# a tree is not known here, so every ignored file counts as work: one left behind
# costs disk, one deleted is gone. The pattern is exact, as in _vet_drop_held:
# its timestamps sort by age.
_vet_prune_prev() {
    local d9='[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]' tree older=""
    # shellcheck disable=SC2231  # the pattern must glob
    for tree in "$(_vet_state)/prev/$1-"${d9}[0-9][0-9][0-9][0-9][0-9]-*; do
        [ -e "$tree" ] || continue
        case "$tree" in
            *.part) rm -rf "$tree"; continue ;;  # a copy that never finished
            *.stranded) [ -e "${tree%.stranded}" ] || rm -f "$tree"; continue ;;
        esac
        if [ -n "$older" ] && [ ! -e "$older.stranded" ] && ! vet_gate_has_local_work "$older" "" all-ignored; then
            rm -rf "$older"
        fi
        older="$tree"
    done
}

# vet_gate_record_passed <name> — record the commit in the last report. Only
# after vet_gate_promote returned 0 in this run, so that commit passed or was
# accepted. Never fatal.
vet_gate_record_passed() {
    local head
    head="$(vet_gate_report_head "$(vet_gate_report_path "$1")")" \
        && vet_gate_record_set "$1" "$head" \
        || log "  [warn] $1: could not record the vetted commit"
}

# vet_gate_commit <name> [keep|vendor] — never fatal. keep: the old tree has local
# work. vendor: it was a vendor copy, kept without looking; with no .git it counts
# as local work to _vet_prune_prev, so no later run drops it.
vet_gate_commit() {
    local name="$1"
    vet_gate_record_passed "$name"
    if [ -n "${VET_GATE_PREV:-}" ]; then
        case "${2:-}" in
            keep) log "  [warn] $name: the replaced install had local changes; kept at $VET_GATE_PREV" ;;
            vendor) log "  [warn] $name: the replaced vendor copy may hold your edits; kept at $VET_GATE_PREV" ;;
            *) rm -rf "$VET_GATE_PREV" ;;
        esac
    fi
    _vet_prune_prev "$name"
}

# vet_gate_install <name> <dir> [keep|vendor] → 0, 1 with <dir> as it was, or 130/143
# when interrupted: swap and commit. An interrupt before the commit puts the old
# tree back. A subshell with global names, for the reasons at _gstack_swap.
vet_gate_install() (
    _install_name="$1" _install_dir="$2" _install_keep="${3:-}"
    VET_GATE_PREV="" VET_GATE_PARKED=0
    trap 'vet_gate_rollback "$_install_name" "$_install_dir" || true' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM HUP
    vet_gate_swap_in "$_install_name" "$_install_dir" || exit 1
    trap - EXIT
    vet_gate_commit "$_install_name" "$_install_keep"
)

# vet_gate_copy_vendor <vendor> <dir> <marker> → 0, 1 the copy failed or <dir>
# is taken, or 130/143 when interrupted. Copied beside <dir> and renamed, so a
# failed or interrupted copy is never taken for an install. Only the copy made
# here is ever removed. A subshell with global names, as at _gstack_swap.
vet_gate_copy_vendor() (
    _copy_from="$1" _copy_to="$2" _copy_marker="$3" _copy_tmp="$2.copy-$$"
    [ -d "$_copy_from" ] || exit 1
    for _copy_path in "$_copy_to" "$_copy_tmp"; do
        if [ -e "$_copy_path" ] || [ -L "$_copy_path" ]; then
            log "  [warn] could not copy $_copy_from to $_copy_to: $_copy_path is in the way; move it, then run ./setup again"
            exit 1
        fi
    done
    trap 'rm -rf "$_copy_tmp"' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM HUP
    if ! { mkdir -p "$(dirname "$_copy_to")" && cp -R "$_copy_from" "$_copy_tmp" \
        && touch "$_copy_tmp/$_copy_marker" && mv "$_copy_tmp" "$_copy_to"; }; then
        log "  [warn] could not copy $_copy_from to $_copy_to"
        exit 1
    fi
)

# A hold marker is the commit the last gate run held. It stops plain runs
# downloading a clone that would be held again.
_vet_hold_file() { printf '%s/holds/%s' "$(_vet_state)" "$1"; }

# vet_gate_hold_get <name> → prints the held commit, or 1 when there is none.
vet_gate_hold_get() {
    local sha
    sha="$(head -n 1 "$(_vet_hold_file "$1")" 2>/dev/null)" && _vet_is_sha "$sha" || return 1
    printf '%s\n' "$sha"
}

# vet_gate_hold_set <name> <sha> — never fatal.
vet_gate_hold_set() {
    local file
    file="$(_vet_hold_file "$1")"
    mkdir -p "$(dirname "$file")" && printf '%s\n' "$2" > "$file" \
        || log "  [warn] $1: could not note the hold; the next run downloads again"
}

# vet_gate_hold_clear <name>
vet_gate_hold_clear() { rm -f "$(_vet_hold_file "$1")"; }

# vet_gate_accept_for <name> → prints SS_VET_ACCEPT when it is <name>'s held
# commit (marker or last report), else 1. One flag serves every source, so
# another source's commit must never become this one's rev.
vet_gate_accept_for() {
    local sha="${SS_VET_ACCEPT:-}"
    _vet_is_sha "$sha" || return 1
    [ "$sha" = "$(vet_gate_hold_get "$1")" ] \
        || [ "$sha" = "$(vet_gate_report_head "$(vet_gate_report_path "$1")")" ] || return 1
    printf '%s\n' "$sha"
}

# vet_gate_review_hint <name> <sha> [setup flags] — how to review the held commit
# and install it.
vet_gate_review_hint() {
    printf 'review with /vet-skill %s/held/%s-%s, then ./setup %s--upgrade-third-party --accept %s' \
        "$(_vet_state)" "$1" "$2" "${3:+$3 }" "$2"
}
