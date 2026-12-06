#!/usr/bin/env bash
# fetch-hig.sh: download Apple's Human Interface Guidelines pages for
# /apple-design into a per-machine cache. Apple's text stays under Apple's
# copyright, so it is never written into this repository.
#
# Usage: fetch-hig.sh [--force]
# Returns at once when the cache is under 90 days old, unless --force.
# APPLE_HIG_CACHE overrides the cache folder (used by tests).
set -euo pipefail

SKILL_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CACHE="${APPLE_HIG_CACHE:-$HOME/.cache/superskills/apple-design}"
STAMP="$CACHE/.pulled"
LIVE="https://developer.apple.com/design/human-interface-guidelines/<page>"
MIN_PAGES=100   # upstream pulls about 123; fewer means pages were skipped
FORCE=0
[ "${1:-}" = "--force" ] && FORCE=1

is_fresh() {
  [ -f "$STAMP" ] && [ -f "$CACHE/hig/design-principles.md" ] \
    && [ -z "$(find "$STAMP" -mtime +90)" ]
}

if [ "$FORCE" -eq 0 ] && is_fresh; then
  echo "HIG cache is current: $CACHE"
  exit 0
fi

if ! command -v node >/dev/null 2>&1; then
  echo "error: Node 18+ is needed to download the HIG pages. Read them live at $LIVE instead." >&2
  exit 2
fi
major="$(node -p 'process.versions.node.split(".")[0]')"
if [ "$major" -lt 18 ]; then
  echo "error: Node $major found; the downloader needs Node 18+. Read the pages live at $LIVE instead." >&2
  exit 2
fi

# One download at a time: parallel reviewers share this cache. A lock left
# behind by a run that was killed is cleared after 30 minutes.
mkdir -p "$CACHE"
LOCK="$CACHE/.lock"
waited=0
until mkdir "$LOCK" 2>/dev/null; do
  if [ -n "$(find "$LOCK" -maxdepth 0 -mmin +30 2>/dev/null)" ]; then rm -rf "$LOCK"; continue; fi
  if [ "$waited" -ge 600 ]; then
    echo "error: another HIG download has held $LOCK for 10 minutes. Read the pages live at $LIVE instead." >&2
    exit 1
  fi
  sleep 2
  waited=$((waited + 2))
done
STAGE="$CACHE/hig.new"
LOOKUP_NEW="$CACHE/hig-lookup.md.new"
trap 'rm -rf "$STAGE" "$LOOKUP_NEW" "$LOCK"' EXIT

# The run that held the lock may have just refreshed the cache.
if [ "$FORCE" -eq 0 ] && is_fresh; then
  echo "HIG cache is current: $CACHE"
  exit 0
fi

fail() {
  if [ -f "$CACHE/hig/design-principles.md" ]; then
    echo "warning: HIG refresh failed ($1); the previous pages in $CACHE are intact and still usable." >&2
  else
    echo "error: HIG download failed ($1). Read the pages live at $LIVE instead." >&2
  fi
  exit 1
}

# Download into a staging folder and swap it in only when complete, so a
# refresh that dies halfway never leaves truncated pages in the cache.
rm -rf "$STAGE" "$LOOKUP_NEW"
node "$SKILL_DIR/scripts/pull-hig.mjs" --out "$STAGE" --lookup "$LOOKUP_NEW" \
  || fail "the downloader exited with an error"
# Guards against a downloader that skips failed pages but still exits 0.
pages="$( (find "$STAGE" -maxdepth 1 -name '*.md' 2>/dev/null || true) | wc -l | tr -d ' ')"
if [ "$pages" -lt "$MIN_PAGES" ] || [ ! -f "$STAGE/design-principles.md" ] || [ ! -s "$LOOKUP_NEW" ]; then
  fail "only $pages pages arrived, expected at least $MIN_PAGES"
fi
cp "$SKILL_DIR/references/liquid-glass.md" "$STAGE/liquid-glass.md"
rm -rf "$CACHE/hig.old"
if [ -d "$CACHE/hig" ]; then mv "$CACHE/hig" "$CACHE/hig.old"; fi
mv "$STAGE" "$CACHE/hig"
mv "$LOOKUP_NEW" "$CACHE/hig-lookup.md"
rm -rf "$CACHE/hig.old"
touch "$STAMP"
echo "HIG pages saved to $CACHE"
