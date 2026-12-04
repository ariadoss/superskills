#!/usr/bin/env bash
# sync-mobilebuildmcp.sh — deliberately refresh vendor/mobilebuildmcp, the
# docs-and-skills snapshot of getsentry/MobileBuildMCP. The snapshot is a
# reference; the runtime is the installed `mobilebuildmcp` binary.
#
# Usage: scripts/sync-mobilebuildmcp.sh --rev <commit-or-tag> [--repo-url <url>]
# Refreshes are maintainer-only and never automatic. The script refuses
# without --rev, and refuses if vendor/mobilebuildmcp has local changes.
# After it runs, update the pins in vendor/mobilebuildmcp/UPSTREAM's Install
# lines and tests/mobilebuildmcp-vendor.bats by hand, then ./tests/run.sh.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VENDOR="$REPO_ROOT/vendor/mobilebuildmcp"
REPO_URL="https://github.com/getsentry/MobileBuildMCP"
REV=""
KEEP="LICENSE README.md CHANGELOG.md SECURITY.md THIRD_PARTY_LICENSES config.example.yaml package.json skills"

die() { echo "error: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --rev) REV="${2:?}"; shift 2 ;;
    --repo-url) REPO_URL="${2:?}"; shift 2 ;;
    *) die "unknown flag: $1 (usage: sync-mobilebuildmcp.sh --rev <commit-or-tag> [--repo-url <url>])" ;;
  esac
done

[ -n "$REV" ] || die "a --rev is required: upgrades are deliberate, never 'latest'"
[ -d "$VENDOR" ] || die "no vendor/mobilebuildmcp to refresh"
if [ -n "$(git -C "$REPO_ROOT" status --porcelain -- vendor/mobilebuildmcp 2>/dev/null)" ]; then
  die "vendor/mobilebuildmcp has uncommitted changes; commit or stash them first"
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/mobilebuildmcp-sync.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

echo "==> fetching $REPO_URL at $REV"
git clone --quiet "$REPO_URL" "$TMP/src" || die "clone failed"
git -C "$TMP/src" checkout --quiet --detach "$REV" || die "revision $REV not found upstream"
COMMIT="$(git -C "$TMP/src" rev-parse HEAD)"
VERSION="$(sed -n 's/^  "version": "\(.*\)",/\1/p' "$TMP/src/package.json" | head -1)"

echo "==> swapping vendor tree (docs and skills only)"
UPSTREAM_NOTE="$(cat "$VENDOR/UPSTREAM")"
rm -rf "$VENDOR"
mkdir -p "$VENDOR"
for f in $KEEP; do
  [ -e "$TMP/src/$f" ] && cp -R "$TMP/src/$f" "$VENDOR/$f"
done
printf '%s\n' "$UPSTREAM_NOTE" > "$VENDOR/UPSTREAM"

echo "==> vendored $REV = $COMMIT (package version ${VERSION:-unknown})"
echo "next, deliberately:"
echo "  1. edit vendor/mobilebuildmcp/UPSTREAM: Pin, Version and Install lines -> $COMMIT / ${VERSION:-?}"
echo "  2. edit tests/mobilebuildmcp-vendor.bats to the same pin"
echo "  3. re-check the Sentry opt-out names in the new README / upstream privacy doc"
echo "  4. ./tests/run.sh"
