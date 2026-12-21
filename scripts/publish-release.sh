#!/usr/bin/env bash
# publish-release.sh [TAG]: publish the GitHub release for a version.
#
# With no argument: release VERSION. Tag it (annotated, at HEAD) and push the
# tag when it does not exist yet. With TAG: release that existing tag
# (backfill); it is never created. Notes are the commit subjects since the
# previous v* tag. Only the highest tag is marked latest. A tag that already
# has a release is left alone, so re-running is safe.
#
# Run by .github/workflows/release.yml on every push to main that changes
# VERSION; needs gh authenticated (GH_TOKEN in CI).
set -euo pipefail

if [ $# -gt 0 ]; then
  tag="$1"
  git rev-parse -q --verify "refs/tags/$tag" >/dev/null \
    || { echo "publish-release: no tag $tag" >&2; exit 1; }
else
  tag="v$(tr -d '[:space:]' < VERSION)"
  if ! git rev-parse -q --verify "refs/tags/$tag" >/dev/null; then
    git tag -a "$tag" -m "${tag#v}"
    git push -q origin "refs/tags/$tag"
    echo "tagged $tag at $(git rev-parse --short HEAD)"
  fi
fi

if gh release view "$tag" >/dev/null 2>&1; then
  echo "$tag already released"
  exit 0
fi

tags="$(git tag --list 'v[0-9]*' | sort -V)"
prev="$(printf '%s\n' "$tags" | awk -v t="$tag" '$0 == t { print p; exit } { p = $0 }')"
highest="$(printf '%s\n' "$tags" | tail -1)"
range="$tag"; [ -z "$prev" ] || range="$prev..$tag"

notes="$(mktemp)"; trap 'rm -f "$notes"' EXIT
git log --no-merges --format='- %s' "$range" > "$notes"
[ -z "$prev" ] || printf '\nFull changelog: %s...%s\n' "$prev" "$tag" >> "$notes"

latest="--latest=false"; [ "$tag" != "$highest" ] || latest="--latest"
gh release create "$tag" --verify-tag --title "$tag" "$latest" --notes-file "$notes"
echo "released $tag"
