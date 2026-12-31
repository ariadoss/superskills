#!/usr/bin/env bash
# qa-stamp.sh — the record the opt-in QA push gate reads.
#
#   qa-stamp.sh record <commit> <report>  /qa-full passed on <commit> (must be HEAD, clean
#                                         tree, report verdict SHIP-READY)
#   qa-stamp.sh revoke <commit>           drop that commit's record
#   qa-stamp.sh check [ref]               exit 0 if recorded, else 1
#
# Turn the gate on with ./setup --qa-gate <repo>; off with
# git config --unset superskills.qaGate. Exit 3: refused.
set -uo pipefail
# shellcheck source=scripts/lib/qa-stamp-lib.sh
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/qa-stamp-lib.sh"

die() { echo "qa-stamp: $*" >&2; exit 3; }
sub="${1:-}"; [ $# -gt 0 ] && shift

case "$sub" in
  record)
    [ $# -eq 2 ] || die "usage: qa-stamp.sh record <commit> <report>"
    commit="$(qs_commit "$1")" || die "unknown commit: $1"
    [ "$commit" = "$(qs_commit HEAD)" ] || die "$1 is not HEAD; record only the commit /qa-full just verified"
    [ -f "$2" ] || die "no report at $2"
    # The template line lists both verdicts, so require one and refuse the other.
    { grep -q '^## VERDICT: SHIP-READY' "$2" && ! grep -q '^## VERDICT:.*NOT READY' "$2"; } \
      || die "$2 does not carry a SHIP-READY verdict"
    top="$(git rev-parse --show-toplevel)" || die "not in a work tree"
    [ -z "$(git -C "$top" status --porcelain --untracked-files=normal --ignore-submodules=none -- . ':(exclude)qa-full-reports')" ] \
      || die "uncommitted changes: the pass would not describe $1. Commit or stash, re-verify, then record"
    qs_record "$commit" "$2" && echo "recorded qa-full pass for $commit" ;;
  revoke)
    [ $# -eq 1 ] || die "usage: qa-stamp.sh revoke <commit>"
    commit="$(qs_commit "$1")" || die "unknown commit: $1"
    qs_revoke "$commit" && echo "revoked: $commit" ;;
  check)
    commit="$(qs_commit "${1:-HEAD}")" || die "unknown ref: ${1:-HEAD}"
    if qs_has "$commit"; then echo "recorded: $commit"; else echo "no qa-full record: $commit" >&2; exit 1; fi ;;
  *) die "usage: qa-stamp.sh record|revoke|check" ;;
esac
