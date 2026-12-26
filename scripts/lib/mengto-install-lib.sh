#!/usr/bin/env bash
# mengto install state machine, used by ./setup for the opt-in `mengto` pack.
# Source vet-gate-lib.sh first: every clone, gate and record goes through it.
#
#   state     meaning                               what mengto_ensure does
#   -------   -----------------------------------   ------------------------------
#   absent    nothing there                         vetted clone; else vendor copy
#   vendor    copy of vendor/mengto-skills (marker) retry the vetted clone, unless
#                                                   held: then only on --upgrade
#   real      .git whose origin is the upstream     leave it; --upgrade re-vets
#   other     anything else, other git repos too    leave it alone
#
# SS_VET_ACCEPT (setup --accept) ignores the hold and vets exactly that commit,
# even after upstream has moved on.
#
# The clone is third-party data: nothing in it is run, sourced or installed, and
# nothing is linked into any tool. It lives outside every tool's directory so
# none of its skills loads until asked for.
#
# The delta base is only ever the clone's own record. vendor/mengto-skills/VETTED
# vouches for the text-only snapshot, so a first install is gated whole.

MENGTO_UPSTREAM_URL_DEFAULT="https://github.com/MengTo/Skills"
MENGTO_VENDOR_MARKER=".superskills-vendor-copy"
MENGTO_RECORD="mengto-skills"  # record, lock and report name

# Callers may define log(); default to stdout so the library works standalone.
if ! declare -F log >/dev/null 2>&1; then
    log() { echo "$@"; }
fi

# mengto_clone_dir → where the clone lives, for ./setup and the loader.
mengto_clone_dir() {
    printf '%s\n' "${SS_MENGTO_DIR:-${MENGTO_DIR:-$HOME/.superskills/third-party/mengto-skills}}"
}

# mengto_clone_vetted <dir> [url] → 0 when <dir> is the upstream clone, at the
# recorded commit, with nothing changed or added. Writes nothing.
mengto_clone_vetted() {
    local dir="$1" url="${2:-$MENGTO_UPSTREAM_URL_DEFAULT}" sha head dirty
    [ "$(mengto_install_state "$dir" "$url")" = real ] || return 1
    sha="$(vet_gate_record_get "$MENGTO_RECORD")" || return 1
    head="$(vet_gate_git -C "$dir" rev-parse HEAD 2>/dev/null)" || return 1
    [ "$head" = "$sha" ] || return 1
    # A plain status rewrites the index; a user config may hide untracked files.
    dirty="$(vet_gate_git -C "$dir" --no-optional-locks status --porcelain --untracked-files=all 2>/dev/null)" || return 1
    [ -z "$dirty" ]
}

# mengto_install_state <dir> [url] → real | vendor | absent | other
mengto_install_state() {
    local url="${2:-$MENGTO_UPSTREAM_URL_DEFAULT}"
    if [ -d "$1/.git" ]; then
        # The config file alone, so an insteadOf rewrite never changes the answer.
        if [ "$(vet_gate_git config --file "$1/.git/config" --get remote.origin.url 2>/dev/null)" = "$url" ]
        then echo real
        else echo other; fi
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

# The commit the last gate run held. It stops plain runs downloading a clone that
# would be held again.
_mengto_hold_file() { printf '%s/holds/%s' "$(_vet_state)" "$MENGTO_RECORD"; }

_mengto_hold_set() {
    local file
    file="$(_mengto_hold_file)"
    mkdir -p "$(dirname "$file")" && printf '%s\n' "$1" > "$file" \
        || log "  [warn] mengto: could not note the hold; the next run downloads again"
}

# How to review the held commit <sha> and install it. The packs are spelled out
# because --packs replaces the saved selection.
_mengto_review_hint() {
    printf 'review with /vet-skill %s/held/%s-%s, then ./setup --packs %s --upgrade-third-party --accept %s' \
        "$(_vet_state)" "$MENGTO_RECORD" "$1" "${SS_PACKS:-coding,mengto}" "$1"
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
    shift 2
    while [ $# -gt 0 ]; do
        case "$1" in --upgrade) upgrade=1 ;; ?*) url="$1" ;; esac
        shift
    done

    if ! _mengto_dir_allowed "$dir"; then
        log "  [error] mengto: $dir must be an absolute path outside every tool's directory"
        return 1
    fi
    if ! vet_gate_lock "$MENGTO_RECORD"; then
        log "  [warn] mengto: another run holds the lock; skipped"
        return 0
    fi
    _mengto_ensure_locked "$dir" "$vendor" "$url" "$upgrade" || rc=$?
    vet_gate_unlock "$MENGTO_RECORD"
    return "$rc"
}

# The state is read here, under the lock, so no other run changes it underneath.
_mengto_ensure_locked() {
    local dir="$1" vendor="$2" url="$3" upgrade="$4" rc=0
    local state base held accept="" rev=HEAD
    if _vet_is_sha "${SS_VET_ACCEPT:-}"; then accept="$SS_VET_ACCEPT" rev="$SS_VET_ACCEPT"; fi
    state="$(mengto_install_state "$dir" "$url")"
    case "$state" in
        absent)
            # A hold describes an install that is gone.
            rm -f "$(_mengto_hold_file)" ;;
        other)
            log "  [warn] mengto: $dir is not a superskills install; left alone"
            return 0 ;;
        real)
            if [ "$upgrade" -eq 0 ]; then
                log "  [ok] mengto skills already installed"
                return 0
            fi ;;
        vendor)
            if [ "$upgrade" -eq 0 ] && [ -z "$accept" ] \
                && held="$(head -n 1 "$(_mengto_hold_file)" 2>/dev/null)"; then
                log "  [info] mengto: the clone is held at $held; $(_mengto_review_hint "$held")"
                return 0
            fi ;;
    esac

    base="$(vet_gate_record_get "$MENGTO_RECORD")" || base="-"
    # Called directly: VET_GATE_STAGED is lost in $(...).
    vet_gate_promote "$MENGTO_RECORD" "$url" "$dir" "$base" "$rev" || rc=$?
    case "$rc" in
        0)
            rm -f "$(_mengto_hold_file)"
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
            # Only a hold (1) is remembered; a failed clone (2) retries each run.
            if [ "$rc" -eq 1 ] \
                && held="$(vet_gate_report_head "$(vet_gate_report_path "$MENGTO_RECORD")")"; then
                _mengto_hold_set "$held"
                log "  [hold] mengto: $(_mengto_review_hint "$held")"
            fi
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
    return "$rc"
}
