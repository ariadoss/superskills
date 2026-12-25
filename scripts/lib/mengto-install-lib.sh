#!/usr/bin/env bash
# mengto install state machine, used by ./setup for the opt-in `mengto` pack.
# Source vet-gate-lib.sh first: every clone, gate and record goes through it.
#
#   state     meaning                               what mengto_ensure does
#   -------   -----------------------------------   ------------------------------
#   absent    nothing there                         vetted clone; else vendor copy
#   vendor    copy of vendor/mengto-skills (marker) retry the vetted clone
#   real      .git present                          leave it; --upgrade re-vets
#   other     anything else                         leave it alone
#
# The clone is third-party data: nothing in it is run, sourced or installed, and
# nothing is linked into any tool. It lives outside every tool's directory so
# none of its skills loads until asked for.

MENGTO_UPSTREAM_URL_DEFAULT="https://github.com/MengTo/Skills"
MENGTO_VENDOR_MARKER=".superskills-vendor-copy"
MENGTO_RECORD="mengto-skills"  # record, lock and report name

# Callers may define log(); default to stdout so the library works standalone.
if ! declare -F log >/dev/null 2>&1; then
    log() { echo "$@"; }
fi

# mengto_install_state <dir> → real | vendor | absent | other
mengto_install_state() {
    if [ -d "$1/.git" ]; then echo real
    elif [ -f "$1/$MENGTO_VENDOR_MARKER" ]; then echo vendor
    elif [ -e "$1" ] || [ -L "$1" ]; then echo other
    else echo absent; fi
}

# A clone under a tool's directory would load every skill in it.
_mengto_dir_allowed() {
    case "$1" in
        "$HOME"/.claude/*|"$HOME"/.codex/*|"$HOME"/.config/opencode/*|"$HOME"/.zcode/*) return 1 ;;
        "$HOME"/.dsh/*|"$HOME"/.continue/*|"$HOME"/.codeium/*|"$HOME"/.augment/*|"$HOME"/.cursor/*) return 1 ;;
        /*) return 0 ;;
        *) return 1 ;;
    esac
}

# Copied beside <dir> and renamed, so an interrupted copy is never taken for one.
_mengto_from_vendor() {
    local dir="$1" vendor="$2" tmp="$1.copy-$$"
    [ -d "$vendor" ] || return 1
    rm -rf "$tmp"
    if mkdir -p "$(dirname "$dir")" && cp -R "$vendor" "$tmp" \
        && touch "$tmp/$MENGTO_VENDOR_MARKER" && mv "$tmp" "$dir"; then
        return 0
    fi
    rm -rf "$tmp"
    return 1
}

# Move the vetted tree to <dir> and record its commit. An existing tree waits in
# the state directory (never beside <dir>) and comes back if the move-in fails.
_mengto_move_in() {
    local dir="$1" prev="" head
    if [ -e "$dir" ]; then
        prev="$(_vet_state)/prev/mengto-skills-$(date +%Y%m%d%H%M%S)-$$"
        mkdir -p "$(dirname "$prev")" && mv "$dir" "$prev" || return 1
    fi
    if ! { mkdir -p "$(dirname "$dir")" && mv "$VET_GATE_STAGED" "$dir"; }; then
        if [ -n "$prev" ]; then
            mv "$prev" "$dir" || log "  [warn] mengto: the previous install is at $prev"
        fi
        return 1
    fi
    head="$(vet_gate_report_head "$(vet_gate_report_path "$MENGTO_RECORD")")" \
        && vet_gate_record_set "$MENGTO_RECORD" "$head" \
        || log "  [warn] mengto: could not record the vetted commit"
    if [ -n "$prev" ]; then rm -rf "$prev"; fi
}

# mengto_ensure <dir> <vendor_dir> [url] [--upgrade] → 0 when <dir> was left
# usable (or the run was skipped), 1 when nothing could be installed.
mengto_ensure() {
    local dir="$1" vendor="$2" url="$MENGTO_UPSTREAM_URL_DEFAULT" upgrade=0 rc=0
    local state base
    shift 2
    while [ $# -gt 0 ]; do
        case "$1" in --upgrade) upgrade=1 ;; ?*) url="$1" ;; esac
        shift
    done

    if ! _mengto_dir_allowed "$dir"; then
        log "  [error] mengto: $dir must be an absolute path outside every tool's directory"
        return 1
    fi
    state="$(mengto_install_state "$dir")"
    case "$state" in
        other)
            log "  [warn] mengto: $dir is not a superskills install; left alone"
            return 0 ;;
        real)
            if [ "$upgrade" -eq 0 ]; then
                log "  [ok] mengto skills already installed"
                return 0
            fi ;;
    esac

    if ! vet_gate_lock "$MENGTO_RECORD"; then
        log "  [warn] mengto: another run holds the lock; skipped"
        return 0
    fi
    base="$(vet_gate_record_get "$MENGTO_RECORD")" \
        || base="$(head -n 1 "$vendor/VETTED" 2>/dev/null)" || base=""
    # Called directly: VET_GATE_STAGED is lost in $(...).
    vet_gate_promote "$MENGTO_RECORD" "$url" "$dir" "${base:--}" || rc=$?
    case "$rc" in
        0)
            # A vendor copy or older clone is replaced; either way it was ours.
            if _mengto_move_in "$dir"; then
                log "  [ok] mengto skills vetted and installed at $dir"
                rc=0
            else
                log "  [warn] mengto: could not move the vetted clone to $dir"
                rc=1
            fi ;;
        3) rc=0 ;;  # busy: promote has warned, and nothing may change
        *)
            rc=0
            if [ "$state" != absent ]; then
                log "  [warn] mengto: not vetted; keeping the $state install at $dir"
            elif _mengto_from_vendor "$dir" "$vendor"; then
                log "  [warn] mengto: not vetted; installed the vendor snapshot (text only) at $dir"
            else
                log "  [error] mengto not installed: no vetted clone and no vendor snapshot at $vendor"
                rc=1
            fi ;;
    esac
    vet_gate_unlock "$MENGTO_RECORD"
    return "$rc"
}
