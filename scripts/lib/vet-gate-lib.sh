#!/usr/bin/env bash
# vet-gate-lib.sh: the one place third-party trees are cloned and vetted.
# Callers (gstack-install-lib, mengto-install-lib, sync-*.sh) never clone or
# scan on their own. Dirs, URLs and the `log` sink are parameters.
#
#   vet_gate_promote <name> <url> <dir> <base|->   clone, gate, then <dir>.vetted-new
#   vet_gate_check <name> <repo> <base|-> <report> [prefix...]
#
# Environment: SS_VETTED_DIR (records and reports), SS_VET_ACCEPT (a 40-hex head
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

_vet_is_sha() { [[ "$1" =~ ^[0-9a-fA-F]{40}$ ]]; }

# git that runs nothing from a third-party tree and ignores the GIT_DIR and
# friends a hook (post-merge runs ./setup) may have exported. LFS stays off: a
# smudge would install content the gate never saw.
_vet_git() (
    # shellcheck disable=SC2046  # one variable name per word
    unset $(git rev-parse --local-env-vars)
    export GIT_LFS_SKIP_SMUDGE=1
    exec git -c core.hooksPath=/dev/null -c filter.lfs.smudge=cat -c filter.lfs.process= \
        -c filter.lfs.required=false "$@"
)

# vet_gate_clone <url> <dest> → 0, or 1 after every attempt failed. <dest> must
# be absent or empty; git removes what a failed clone created and nothing else.
vet_gate_clone() {
    local url="$1" dest="$2" i
    local attempts="${VET_GATE_CLONE_ATTEMPTS:-3}" backoff="${VET_GATE_CLONE_BACKOFF:-2}"
    for ((i = 1; i <= attempts; i++)); do
        if _vet_git clone --depth 1 --single-branch --no-tags --quiet -- "$url" "$dest" 2>/dev/null; then
            return 0
        fi
        log "  [warn] clone of $url failed (attempt $i/$attempts)"
        if [ "$i" -lt "$attempts" ]; then sleep "$backoff"; fi
    done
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

# vet_gate_report_head <report> → prints the commit that was scanned, or 1.
# Install exactly this commit: the repo's HEAD may move after the scan.
vet_gate_report_head() {
    local head
    head="$(_vet_report "$1" | sed -n 2p)"
    _vet_is_sha "$head" || return 1
    printf '%s\n' "$head"
}

# vet_gate_check <name> <repo> <base|-> <report> [prefix...] → 0 pass, 1 hold.
# Passes only on exit 0 with a passing report for the repo's HEAD.
vet_gate_check() {
    local name="$1" repo="$2" base="$3" report="$4" root prefix rc=0
    local verdict="" head="" counts="" reasons=""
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

    mkdir -p "$(dirname "$report")" && rm -f "$report"
    python3 -I "$root/scripts/vet_gate.py" "${args[@]}" > "$report" 2>/dev/null || rc=$?
    { read -r verdict; read -r head; read -r counts; read -r reasons; } < <(_vet_report "$report") || true

    if [ "$rc" -eq 0 ] && [ "$verdict" = pass ] && _vet_is_sha "$head" \
        && [ "$head" = "$(_vet_git -C "$repo" rev-parse HEAD 2>/dev/null)" ]; then
        log "  [ok] $name vetted: $counts"
        return 0
    fi
    log "  [hold] $name: ${reasons:-the gate gave no passing result (exit $rc)}; report at $report"
    return 1
}

# Create <lock> holding this shell's PID. A lock whose process is gone is
# replaced; the mkdir guard lets only one caller do that at a time.
_vet_lock() {
    local lock="$1" holder rc=1
    (set -C; echo "$$" > "$lock") 2>/dev/null && return 0
    mkdir "$lock.break" 2>/dev/null || return 1
    holder="$(cat "$lock" 2>/dev/null)" || holder=""
    if [ -n "$holder" ] && ! kill -0 "$holder" 2>/dev/null; then
        rm -f "$lock"
        if (set -C; echo "$$" > "$lock") 2>/dev/null; then rc=0; fi
    fi
    rmdir "$lock.break"
    return "$rc"
}

# vet_gate_promote <name> <url> <dir> <base|->
#   0  vetted tree is at <dir>.vetted-new; the caller does the swap
#   1  held; the tree is at <dir>.held-<sha> (the newest only, until a pass) for /vet-skill
#   2  clone or staging failed
#   3  another run holds <dir>.vet-lock; nothing was touched
# The body is a subshell so its cleanup traps never replace the caller's.
vet_gate_promote() (
    name="$1" url="$2" dir="$3" base="$4"
    out="$dir.vetted-new" lock="$dir.vet-lock" staging=""
    report="$(_vet_dir)/reports/$name.json"

    mkdir -p "$(dirname "$dir")" || exit 2
    if ! _vet_lock "$lock"; then
        log "  [warn] $name: another vet is running (lock $lock); nothing changed"
        exit 3
    fi
    trap 'rm -rf "$lock" ${staging:+"$staging"}' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM HUP

    rm -rf "$out" "$dir".vet-staging.*
    # The clone goes one level down: mktemp makes owner-only directories.
    staging="$(mktemp -d "$dir.vet-staging.XXXXXX")" || exit 2
    tree="$staging/tree"
    vet_gate_clone "$url" "$tree" || exit 2
    vet_gate_fetch_base "$tree" "$base"
    if vet_gate_check "$name" "$tree" "$base" "$report"; then
        mv "$tree" "$out" || exit 2
        rm -rf "$dir".held-*  # unvetted content has no reason to stay
        exit 0
    fi

    sha="$(_vet_git -C "$tree" rev-parse HEAD 2>/dev/null)" || sha=""
    _vet_is_sha "$sha" || sha=unknown
    rm -rf "$dir".held-*
    if mv "$tree" "$dir.held-$sha"; then
        log "  [hold] $name: held tree kept at $dir.held-$sha"
    fi
    exit 1
)
