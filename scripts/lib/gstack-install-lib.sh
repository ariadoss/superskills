#!/usr/bin/env bash
# gstack install state machine, used by ./setup. Every clone goes through
# vet-gate-lib.sh, and nothing from it runs before the gate has passed.
#
# Goal: a REAL clone of github.com/garrytan/gstack ends up at $GSTACK_DIR, and
# the markdown-only vendor snapshot (vendor/gstack) is only ever a stopgap.
#
#   state     meaning                                   what ensure() does
#   -------   ---------------------------------------   ------------------------------
#   real      .git present, VERSION present             leave it alone
#   vendor    installed from vendor/gstack (marker)     retry the real clone; promote,
#                                                       unless held: then only on
#                                                       --upgrade or a matching accept;
#                                                       a replaced copy is kept
#   partial   directory exists but no VERSION           move it aside, clone fresh
#   absent    nothing there                             clone; else vendor copy
#
# Clones are staged in the vet state directory and moved into place only once
# vetted, so a failed, held or interrupted clone never leaves anything in
# $GSTACK_DIR. A hold falls back like a failed clone.
#
# A real install changes only through gstack_upgrade (./setup
# --upgrade-third-party): a hold or any failure leaves it as it was, with no
# vendor fallback. gstack_drift_warn reports changes made any other way.
#
# Pure-ish: everything is parameterised (dirs, URL, attempts, backoff, the
# `log` sink) so bats can drive it against a local bare repo with no network.

GSTACK_UPSTREAM_URL_DEFAULT="https://github.com/garrytan/gstack.git"
GSTACK_VENDOR_MARKER=".superskills-vendor-copy"
GSTACK_RECORD="gstack"  # record, lock, marker and report name

# Callers may define log(); default to stdout so the library works standalone.
if ! declare -F log >/dev/null 2>&1; then
    log() { echo "$@"; }
fi

# shellcheck source=scripts/lib/vet-gate-lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/vet-gate-lib.sh"

# gstack_default_dir → where ./setup installs gstack.
gstack_default_dir() { printf '%s\n' "$HOME/.claude/skills/gstack"; }

# gstack_install_state <dir> → real | vendor | partial | absent
gstack_install_state() {
    local dir="$1"
    if [ ! -e "$dir" ]; then echo absent; return 0; fi
    if [ -f "$dir/VERSION" ]; then
        if [ -f "$dir/$GSTACK_VENDOR_MARKER" ] && [ ! -d "$dir/.git" ]; then echo vendor; else echo real; fi
        return 0
    fi
    echo partial
}

# gstack_keep_skills <dir>: add every name in $GSTACK_KEEP_SKILLS that the
# clone's opt-in manifest lists to gstack's saved skill_includes. gstack 1.109
# installs only its core pack by default, and every later run of its own setup
# (/gstack-upgrade, its auto-update) prunes the other skill links it owns, so
# without this the coding pack's browse and
# setup-browser-cookies vanish at the first gstack upgrade. Only adds, never
# removes; core names are skipped (gstack refuses them as includes); a gstack
# without packs has neither file and is left alone. Never fatal.
gstack_keep_skills() {
    local dir="$1" cfg="$1/bin/gstack-config" manifest="$1/packs/opt-in-manifest.json"
    local current merged name added=""
    [ -n "${GSTACK_KEEP_SKILLS:-}" ] && [ -x "$cfg" ] && [ -f "$manifest" ] || return 0
    current="$("$cfg" get skill_includes 2>/dev/null)" || current=""
    merged="$current"
    for name in $GSTACK_KEEP_SKILLS; do
        grep -Eq "\"name\"[[:space:]]*:[[:space:]]*\"$name\"" "$manifest" || continue
        case ",$merged," in *",$name,"*) continue ;; esac
        merged="${merged:+$merged,}$name"
        added="${added:+$added }$name"
    done
    [ -n "$added" ] || return 0
    # GSTACK_SETUP_RUNNING skips gstack's own relink: the caller links next.
    if GSTACK_SETUP_RUNNING=1 "$cfg" set skill_includes "$merged" >/dev/null 2>&1; then
        log "  [ok] gstack will keep these across its own upgrades: $added"
    else
        log "  [warn] could not save gstack's skill_includes; a gstack upgrade may drop: $added"
    fi
    return 0
}

# gstack prints why its setup failed, and the fix, so its output is kept.
_gstack_setup_log() { printf '%s/logs/%s-setup.log' "$(_vet_state)" "$GSTACK_RECORD"; }

# _gstack_own_setup <dir> [flag...] — run gstack's bundled setup quietly, if
# present, and return its status.
_gstack_own_setup() {
    local dir="$1"
    shift
    [ -x "$dir/setup" ] || return 0
    gstack_keep_skills "$dir"
    local out
    out="$(_gstack_setup_log)"
    mkdir -p "$(dirname "$out")" || return 1
    (cd "$dir" && ./setup -q "$@" >"$out" 2>&1)
}

# gstack_run_own_setup <dir> — the same, never fatal.
gstack_run_own_setup() {
    _gstack_own_setup "$1" --no-prefix || {
        log "  [warn] gstack's own setup failed — skills may need manual activation; see $(_gstack_setup_log)"
    }
    return 0
}

# gstack_install_from_vendor <vendor_dir> <dir> — copy the snapshot into place,
# marked so the next run knows to try the real clone again. <dir> must not exist.
gstack_install_from_vendor() { vet_gate_copy_vendor "$1" "$2" "$GSTACK_VENDOR_MARKER"; }

# The delta base: our record, else the commit the vendor snapshot was vetted at,
# else - (the whole tree). SS_VETTED_DIR points the record reader at the vendor
# dir, so it reads the VETTED file there.
_gstack_base() {
    vet_gate_record_get "$GSTACK_RECORD" \
        || SS_VETTED_DIR="$1" vet_gate_record_get VETTED \
        || echo -
}

# Run "$@" with the clone retry settings gstack has always honoured.
_gstack_with_retries() {
    local VET_GATE_CLONE_ATTEMPTS="${GSTACK_CLONE_ATTEMPTS:-${VET_GATE_CLONE_ATTEMPTS:-3}}"
    local VET_GATE_CLONE_BACKOFF="${GSTACK_CLONE_BACKOFF:-${VET_GATE_CLONE_BACKOFF:-2}}"
    "$@"
}

# Remember the commit the gate just held, and say how to accept it. Sets nothing
# when the report names no commit.
_gstack_note_hold() {
    local held
    held="$(vet_gate_report_head "$(vet_gate_report_path "$GSTACK_RECORD")")" || return 0
    vet_gate_hold_set "$GSTACK_RECORD" "$held"
    log "  [hold] gstack: report at $(vet_gate_report_path "$GSTACK_RECORD"); $(vet_gate_review_hint "$GSTACK_RECORD" "$held")"
}

# → the installed commit. Only <dir>'s own repository: git would otherwise
# answer from one further up.
_gstack_head() {
    [ -e "$1/.git" ] || return 1
    vet_gate_git -C "$1" rev-parse --verify --quiet HEAD 2>/dev/null
}

# An install from before the vet gate has no record. Its HEAD becomes one only
# when it is the pinned commit, or an upstream commit that descends from it; a
# commit made in the install is never taken as vetted.
_gstack_adopt() {
    local dir="$1" vendor="$2" pin head local_commit
    vet_gate_record_get "$GSTACK_RECORD" >/dev/null && return 0
    pin="$(SS_VETTED_DIR="$vendor" vet_gate_record_get VETTED)" || return 0
    head="$(_gstack_head "$dir")" || return 0
    if [ "$head" != "$pin" ]; then
        vet_gate_git -C "$dir" merge-base --is-ancestor "$pin" "$head" 2>/dev/null || return 0
        local_commit="$(vet_gate_git -C "$dir" rev-list -n 1 "$head" --not --remotes 2>/dev/null)" || return 0
        [ -z "$local_commit" ] || return 0
    fi
    log "  [warn] gstack had no vetted record; adopting the installed $head as the baseline"
    vet_gate_record_set "$GSTACK_RECORD" "$head" || true
}

# gstack_upgrade <dir> <vendor_dir> [url] — vet upstream against what is
# installed and swap it in. Only for a real install; never fatal to it: a hold,
# a failed clone, move or gstack setup leaves <dir> and the record as they were.
gstack_upgrade() { _gstack_upgrade linked "$@"; }

# gstack_upgrade_unlinked <dir> <vendor_dir> [url]: gstack_upgrade for a user
# without the gstack pack. gstack's own setup has to run (it builds what the
# coding pack's skills use) and links its skills as it goes; those it added are
# removed again. ./setup then links what the selected packs name.
gstack_upgrade_unlinked() { _gstack_upgrade unlinked "$@"; }

# _gstack_upgrade <linked|unlinked> <dir> <vendor_dir> [url]
_gstack_upgrade() {
    local mode="$1" dir="$2" vendor="$3" url="${4:-$GSTACK_UPSTREAM_URL_DEFAULT}" rc=0 skills before=""
    skills="$(dirname "$dir")"
    if ! vet_gate_lock "$GSTACK_RECORD"; then
        log "  [warn] gstack: $(vet_gate_lock_why "$GSTACK_RECORD"); skipped"
        return 0
    fi
    # Held through gstack's setup: the old tree may still have to come back.
    if [ "$mode" = unlinked ]; then before="$(_gstack_entries "$skills")"; fi
    _gstack_with_retries _gstack_upgrade_locked "$mode" "$dir" "$vendor" "$url" || rc=$?
    if [ "$mode" = unlinked ]; then _gstack_unlink_added "$skills" "$dir" "$before"; fi
    vet_gate_unlock "$GSTACK_RECORD"
    return "$rc"
}

_gstack_upgrade_locked() {
    local mode="$1" dir="$2" vendor="$3" url="$4" rc=0 base rev=HEAD accept keep="" why=""
    [ "$(gstack_install_state "$dir")" = real ] || return 0
    if accept="$(vet_gate_accept_for "$GSTACK_RECORD")"; then rev="$accept"; fi
    _gstack_adopt "$dir" "$vendor"
    base="$(_gstack_base "$vendor")"

    # Called directly: VET_GATE_STAGED is lost in $(...).
    vet_gate_promote "$GSTACK_RECORD" "$url" "$dir" "$base" "$rev" || rc=$?
    case "$rc" in
        0) vet_gate_hold_clear "$GSTACK_RECORD" ;;
        1) _gstack_note_hold; return 0 ;;
        3) return 0 ;;  # busy: promote has warned
        130|143) return "$rc" ;;  # interrupted: passed up, so ./setup stops
        *) log "  [warn] gstack: clone failed; kept the installed gstack"; return 0 ;;
    esac

    if vet_gate_has_local_work "$dir" "$base"; then keep=keep; fi
    # Nothing to swap: a clean install is already at the commit that just passed.
    if [ -z "$keep" ] && ! gstack_drifted "$dir" \
        && [ "$(vet_gate_report_head "$(vet_gate_report_path "$GSTACK_RECORD")")" = "$(_gstack_head "$dir")" ]; then
        vet_gate_discard_staged "$GSTACK_RECORD" "$dir"
        vet_gate_record_passed "$GSTACK_RECORD"
        log "  [ok] gstack is already current ($(cat "$dir/VERSION" 2>/dev/null))"
        return 0
    fi
    rc=0
    _gstack_swap "$mode" "$dir" "$keep" || rc=$?
    case "$rc" in
        0) ;;
        1) log "  [hold] gstack: the upgrade's move-in failed; kept the previous install"; return 0 ;;
        2|4)
            if [ "$rc" -eq 4 ]; then why=" (bun was not found; install it from https://bun.sh)"; fi
            log "  [hold] gstack: the new version's setup failed$why; kept the previous install; see $(_gstack_setup_log)"
            return 0 ;;
        3) log "  [hold] gstack: the upgrade failed and the previous install is not back in place"; return 0 ;;
        # Passed up, so Ctrl-C stops ./setup too.
        *) log "  [hold] gstack: the upgrade was interrupted; the installed commit is $(_gstack_head "$dir" || echo unknown)"; return "$rc" ;;
    esac
    log "  [ok] gstack upgraded ($(cat "$dir/VERSION" 2>/dev/null))"
}

# gstack's setup registers its Claude Code hooks unless its config says no.
# Said, not switched off: "off" would also remove a hook the user wants.
_gstack_warn_hooks() {
    [ -x "$1/setup" ] || return 0
    log "  [warn] gstack's own setup may change ~/.claude/settings.json (hooks); to turn them off: $1/bin/gstack-config set timeline_stop_hook no, and set destructive_guard off"
}

# → the directory gstack reads its config from: the first set, as in gstack's
# bin/gstack-state-root.sh (docs/state-root.md). Copied, not sourced.
_gstack_state_root() {
    local root="${GSTACK_STATE_ROOT:-${GSTACK_HOME:-${GSTACK_STATE_DIR:-}}}"
    if [ -z "$root" ]; then
        case "${CLAUDE_PLUGIN_ROOT:-}" in *[Gg][Ss][Tt][Aa][Cc][Kk]*) root="${CLAUDE_PLUGIN_DATA:-}" ;; esac
    fi
    printf '%s\n' "${root:-$HOME/.gstack}"
}

# → 0 when gstack's config holds a prefix choice. Read as text: gstack-config
# answers false for a key nobody set. Only that root: gstack merges ~/.gstack
# for its privacy keys alone.
_gstack_prefix_saved() {
    grep -Eq '^skill_prefix:[[:space:]]*(true|false)([[:space:]]|$)' "$(_gstack_state_root)/config.yaml" 2>/dev/null
}

# _gstack_prefixed_install <skills> <dir> → 0 when gstack's links there use the
# prefixed names. Some skills are gstack-<name> in both namings and prove
# nothing: a folder of that name in the clone (gstack-upgrade), and ship or any
# other in gstack's GSTACK_PREFIXED_SKILLS. That list is read, never sourced.
_gstack_prefixed_install() {
    local skills="$1" dir="$2" entry name always
    always="$(sed -n 's/^GSTACK_PREFIXED_SKILLS="\([^"]*\)".*/\1/p' \
        "$dir/bin/gstack-install-registry.sh" 2>/dev/null)" || always=""
    for entry in "$skills"/gstack-*; do
        name="${entry##*/gstack-}"
        [ -e "$dir/gstack-$name" ] && continue
        case " ship $always " in *" $name "*) continue ;; esac
        _gstack_ownership "$entry" "$dir" >/dev/null && return 0
    done
    return 1
}

# _gstack_swap <linked|unlinked> <dir> <keep|""> — move the staged tree in and run
# gstack's setup.
# Its own subshell, so the traps that restore the old tree on an interrupt never
# replace the caller's. The traps' names are not local anywhere: bash 3.2 drops
# the callers' locals before an EXIT trap runs.
# → 0, 1 the move-in failed, 2 gstack's setup failed, 3 the old tree could not
# be put back, 4 as 2 with no bun to be found, 130/143 interrupted.
_gstack_swap() (
    _swap_dir="$2" _swap_keep="$3"
    _swap_mode="$1"
    VET_GATE_PREV="" VET_GATE_PARKED=0
    trap 'vet_gate_rollback "$GSTACK_RECORD" "$_swap_dir" || exit 3' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM HUP
    vet_gate_swap_in "$GSTACK_RECORD" "$_swap_dir" || exit 1
    # A shell without bun on PATH (an agent's, a non-login one) would fail
    # gstack's setup. ./setup installs bun only for a non-real install.
    # gstack's own bun installer puts it in ~/.local/bin.
    if [ -d "$HOME/.bun/bin" ]; then PATH="$HOME/.bun/bin:$PATH"; fi
    if [ -d "$HOME/.local/bin" ]; then PATH="$PATH:$HOME/.local/bin"; fi
    _gstack_warn_hooks "$_swap_dir"
    # Without the pack gstack is the user's own: no flag, so gstack's setup uses
    # the prefix choice they saved. With none saved it would pick short names, so
    # links that are already prefixed are named to it.
    if [ "$_swap_mode" = linked ]; then
        set -- --no-prefix
    elif ! _gstack_prefix_saved && _gstack_prefixed_install "$(dirname "$_swap_dir")" "$_swap_dir"; then
        set -- --prefix
    else
        set --
    fi
    if ! _gstack_own_setup "$_swap_dir" "$@"; then
        command -v bun >/dev/null 2>&1 || exit 4
        exit 2
    fi
    trap - EXIT
    vet_gate_commit "$GSTACK_RECORD" "$_swap_keep"
)

# The names in a skills directory, one per line.
_gstack_entries() {
    local entry
    for entry in "$1"/* "$1"/.[!.]*; do
        { [ -e "$entry" ] || [ -L "$entry" ]; } && printf '%s\n' "${entry##*/}"
    done
    return 0
}

# _gstack_ownership <entry> <dir> → prints what proves <entry> is gstack's: link
# (into the clone), marker (gstack's own) or skill (its SKILL.md links in); 1
# when nothing does.
_gstack_ownership() {
    if [ -L "$1" ]; then
        case "$(readlink "$1")" in "$2"|"$2"/*) echo link; return 0 ;; esac
    elif [ -f "$1/.gstack-owned" ]; then
        echo marker; return 0
    elif [ -L "$1/SKILL.md" ]; then
        case "$(readlink "$1/SKILL.md")" in "$2"/*) echo skill; return 0 ;; esac
    fi
    return 1
}

# Remove every skill entry gstack's setup made that is not in <before>. Only
# what is provably gstack's.
_gstack_unlink_added() {
    local skills="$1" dir="$2" before="$3" name entry
    while IFS= read -r name; do
        [ -n "$name" ] || continue
        case $'\n'"$before"$'\n' in *$'\n'"$name"$'\n'*) continue ;; esac
        entry="$skills/$name"
        case "$(_gstack_ownership "$entry" "$dir")" in
            link) rm -f "$entry" ;;
            marker) rm -rf "$entry" ;;
            skill) rm -f "$entry/SKILL.md"; rmdir "$entry" 2>/dev/null || true ;;
        esac
    done <<<"$(_gstack_entries "$skills")"
    return 0
}

# → 0 when a real install's HEAD is not the vetted record. Offline. With no
# record there is nothing to compare.
gstack_drifted() {
    local dir="$1" record
    [ "$(gstack_install_state "$dir")" = real ] || return 1
    record="$(vet_gate_record_get "$GSTACK_RECORD")" || return 1
    [ "$(_gstack_head "$dir")" != "$record" ]
}

# gstack_drift_warn <dir> — for every ./setup run. Reads only; never fatal.
gstack_drift_warn() {
    local dir="$1" cfg
    cfg="$(_gstack_state_root)/config.yaml"
    # shellcheck disable=SC2088  # printed for the user to paste, never expanded here
    local fix="~/.claude/skills/gstack/bin/gstack-config set auto_upgrade false"
    [ "$(gstack_install_state "$dir")" = real ] || return 0
    if gstack_drifted "$dir"; then
        # The install's own gstack-config is as unvetted as the rest of it.
        fix="set auto_upgrade: false in $cfg"
        log "  [warn] gstack changed outside superskills since the last vet (likely its own auto-upgrade); run /superskills-upgrade to vet it"
    fi
    # The last assignment wins, as in gstack-config. Text only: never sourced.
    if grep -E '^auto_upgrade:' "$cfg" 2>/dev/null | tail -n 1 \
        | grep -Eq '^auto_upgrade:[[:space:]]*true([[:space:]]|$)'; then
        log "  [warn] gstack's auto_upgrade is on, so it upgrades past the vet gate. To route upgrades through the gate: $fix"
    fi
    return 0
}

# gstack_ensure <dir> <vendor_dir> [url] [--upgrade] — drive the state machine.
# Exit 0 when gstack is usable (real or vendor) or the run was skipped, 1 when
# nothing could be installed, 130/143 when interrupted in the clone, the move-in
# or the vendor copy.
gstack_ensure() {
    local dir="$1" vendor="$2" url="$GSTACK_UPSTREAM_URL_DEFAULT" upgrade=0 rc=0 run_setup=0
    shift 2
    while [ $# -gt 0 ]; do
        case "$1" in --upgrade) upgrade=1 ;; ?*) url="$1" ;; esac
        shift
    done

    if ! vet_gate_lock "$GSTACK_RECORD"; then
        log "  [warn] gstack: $(vet_gate_lock_why "$GSTACK_RECORD"); skipped"
        return 0
    fi
    _gstack_with_retries _gstack_ensure_locked "$dir" "$vendor" "$url" "$upgrade" || rc=$?
    vet_gate_unlock "$GSTACK_RECORD"

    # Outside the lock: gstack's own setup can take minutes.
    if [ "$run_setup" -ne 0 ]; then
        gstack_run_own_setup "$dir"
        if [ "$(gstack_install_state "$dir")" = real ]; then
            log "  [ok] gstack installed ($(cat "$dir/VERSION" 2>/dev/null))"
        fi
    fi
    return "$rc"
}

# The state is read here, under the lock. Sets gstack_ensure's run_setup when it
# put a new tree at <dir>.
_gstack_ensure_locked() {
    local dir="$1" vendor="$2" url="$3" upgrade="$4" rc=0
    local state held accept="" rev=HEAD aside why keep=""
    # Read before the marker it is matched against is cleared.
    if accept="$(vet_gate_accept_for "$GSTACK_RECORD")"; then rev="$accept"; fi
    state="$(gstack_install_state "$dir")"

    case "$state" in
        real)
            log "  [ok] gstack already installed ($(cat "$dir/VERSION" 2>/dev/null))"
            return 0 ;;
        partial)
            aside="$(_vet_stamped_path "${dir}.broken")"
            # Going on would be wrong: the move-in replaces $dir, and the vendor copy
            # refuses a taken one.
            if ! mv "$dir" "$aside"; then
                log "  [warn] gstack dir $dir has no VERSION and could not be moved to $aside; left as it is. Move it somewhere safe, then run ./setup again"
                return 1
            fi
            log "  [warn] gstack dir had no VERSION; moved aside to $aside"
            vet_gate_hold_clear "$GSTACK_RECORD" ;;
        vendor)
            if [ "$upgrade" -eq 0 ] && [ -z "$accept" ] \
                && held="$(vet_gate_hold_get "$GSTACK_RECORD")"; then
                log "  [hold] gstack: the clone is held at $held; $(vet_gate_review_hint "$GSTACK_RECORD" "$held")"
                return 0
            fi
            log "  [install] gstack is on the vendor copy ($(cat "$dir/VERSION" 2>/dev/null)) — trying the real clone again" ;;
        absent)
            # A hold describes an install that is gone.
            vet_gate_hold_clear "$GSTACK_RECORD"
            log "  [install] gstack (Garry Tan) — virtual engineering team skills" ;;
    esac

    # Called directly: VET_GATE_STAGED is lost in $(...).
    vet_gate_promote "$GSTACK_RECORD" "$url" "$dir" "$(_gstack_base "$vendor")" "$rev" || rc=$?
    case "$rc" in
        0)
            vet_gate_hold_clear "$GSTACK_RECORD"
            # A vendor copy is the user's to edit: always kept, never compared.
            if [ "$state" = vendor ]; then keep=vendor; fi
            vet_gate_install "$GSTACK_RECORD" "$dir" "$keep" || rc=$?
            case "$rc" in
                0) ;;
                130|143) return "$rc" ;;  # interrupted: passed up, so ./setup stops
                *)
                    log "  [warn] gstack: could not move the vetted clone to $dir"
                    return 1 ;;
            esac
            run_setup=1
            if [ "$state" = "vendor" ]; then
                log "  [ok] gstack cloned — promoted from vendor copy to a real install"
            else
                log "  [ok] gstack cloned"
            fi
            return 0 ;;
        3) return 0 ;;  # busy: promote has warned, and nothing may change
        130|143) return "$rc" ;;  # interrupted: not a failed clone
    esac

    # Only a hold (1) is remembered; a failed clone (2) retries each run.
    why="clone failed"
    if [ "$rc" -eq 1 ]; then
        why="clone held by the vet gate"
        _gstack_note_hold
    fi
    if [ "$state" = "vendor" ]; then
        log "  [warn] gstack $why — still on the vendor copy; browser skills (like /browse) need the real clone."
        return 0
    fi
    local copied=0
    gstack_install_from_vendor "$vendor" "$dir" || copied=$?
    case "$copied" in
        0)
            run_setup=1
            log "  [warn] gstack $why — installed the vendor copy ($(cat "$dir/VERSION" 2>/dev/null)) as a stopgap."
            log "         Browser skills (like /browse) need the real clone."
            return 0 ;;
        130|143) return "$copied" ;;  # interrupted: passed up, so ./setup stops
    esac
    log "  [error] gstack not installed — $why and no usable vendor copy at $vendor"
    # A held clone is never something to install by hand.
    if [ "$rc" -ne 1 ]; then
        log "          Retry later, through the vet gate: ./setup --upgrade-third-party"
    fi
    return 1
}
