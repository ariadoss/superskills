#!/usr/bin/env bash
# Sync the public fundraising-skills repo from this Superskills checkout.
# FUNDRAISING_EXPORT_REMOTE is only for a local, hermetic test remote.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REMOTE="${FUNDRAISING_EXPORT_REMOTE:-git@github.com:ariadoss/fundraising-skills.git}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

git clone -q "$REMOTE" "$TMP/fundraising-skills"
"$ROOT/scripts/export-fundraising.sh" "$TMP/fundraising-skills"
git -C "$TMP/fundraising-skills" add README.md LICENSE .gitignore \
  create-pitch-deck review-pitch-deck
if git -C "$TMP/fundraising-skills" diff --cached --quiet; then
  echo "fundraising-skills already matches Superskills"
  exit 0
fi
git -C "$TMP/fundraising-skills" -c user.name='github-actions[bot]' \
  -c user.email='41898282+github-actions[bot]@users.noreply.github.com' \
  commit -qm "Sync fundraising skills from Superskills v$(tr -d '[:space:]' < "$ROOT/VERSION")"
git -C "$TMP/fundraising-skills" push -q origin HEAD:main
echo "fundraising-skills synced from Superskills"
