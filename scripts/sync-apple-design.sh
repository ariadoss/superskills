#!/usr/bin/env bash
# sync-apple-design.sh: deliberately refresh design-skills/apple-design, the
# in-tree copy of dickwu/apple-design-skill. Only the MIT parts are copied:
# SKILL.md, LICENSE, the hand-written guides and the pull-hig.mjs downloader.
# Apple's pages (references/hig/*, hig-lookup.md) are never vendored;
# scripts/fetch-hig.sh downloads them per machine.
#
# Usage: scripts/sync-apple-design.sh --rev <commit> [--repo-url <url>]
# Maintainer-only, never automatic. Refuses without --rev or with local
# changes. Afterwards update the pin and "Script sha256" in UPSTREAM and the
# PIN in tests/apple-design-vendor.bats by hand, re-vet the diff of
# pull-hig.mjs, then ./tests/run.sh.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SKILL="$REPO_ROOT/design-skills/apple-design"
REPO_URL="https://github.com/dickwu/apple-design-skill"
REV=""

die() { echo "error: $*" >&2; exit 1; }
sha256() {
  if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1"; else sha256sum "$1"; fi | cut -d' ' -f1
}

while [ $# -gt 0 ]; do
  case "$1" in
    --rev) REV="${2:?}"; shift 2 ;;
    --repo-url) REPO_URL="${2:?}"; shift 2 ;;
    *) die "unknown flag: $1 (usage: sync-apple-design.sh --rev <commit> [--repo-url <url>])" ;;
  esac
done

[ -n "$REV" ] || die "a --rev is required: upgrades are deliberate, never 'latest'"
if [ -n "$(git -C "$REPO_ROOT" status --porcelain -- design-skills/apple-design 2>/dev/null)" ]; then
  die "design-skills/apple-design has uncommitted changes; commit or stash them first"
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/apple-design-sync.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

echo "==> fetching $REPO_URL at $REV"
git clone --quiet "$REPO_URL" "$TMP/src" || die "clone failed"
git -C "$TMP/src" checkout --quiet --detach "$REV" || die "revision $REV not found upstream"
COMMIT="$(git -C "$TMP/src" rev-parse HEAD)"
SRC="$TMP/src"
DESC="$(sed -n 's/^description: //p' "$SRC/SKILL.md" | head -1)"
case "$DESC" in
  ''|'>'*|'|'*) die "upstream description is missing or multi-line ('$DESC'); check its frontmatter by hand" ;;
esac
# Upstream frontmatter keys other than name and description are not carried over.
EXTRA="$(awk '/^---$/ {f++; next} f==1 && /^[A-Za-z_-]+:/ {sub(/:.*/, ""); print}' "$SRC/SKILL.md" \
  | grep -vxE 'name|description' || true)"

echo "==> rebuilding the vendored files (MIT parts only)"
mkdir -p "$SKILL/references" "$SKILL/scripts"
rm -f "$SKILL/SKILL.md" "$SKILL/LICENSE" "$SKILL/scripts/pull-hig.mjs" "$SKILL"/references/*.md
cp "$SRC/LICENSE" "$SKILL/LICENSE"
cp "$SRC/scripts/pull-hig.mjs" "$SKILL/scripts/pull-hig.mjs"
for f in code-audit.md cross-platform.md heritage.md; do
  cp "$SRC/references/$f" "$SKILL/references/$f"
done
cp "$SRC/references/hig/liquid-glass.md" "$SKILL/references/liquid-glass.md"

{
  cat <<EOF
---
name: apple-design
description: $DESC
metadata:
  author: dickwu
  upstream: $REPO_URL/tree/$COMMIT
---

EOF
  # Quoted heredoc: the backticks below are Markdown, not shell.
  cat <<'EOF'
> **Where the files are in this superskills copy.** Apple's own guideline text stays under
> Apple's copyright, so the `references/hig/` folder and `references/hig-lookup.md` named
> below are not shipped. They are downloaded to `~/.cache/superskills/apple-design/` on this
> machine. Read every `references/hig/...` path below as
> `~/.cache/superskills/apple-design/hig/...`, and `references/hig-lookup.md` as
> `~/.cache/superskills/apple-design/hig-lookup.md`. The other `references/` files are in this
> skill's directory.
> If `scripts/` or `references/` are not next to this file (some hosts link only `SKILL.md`),
> resolve this file's symlink (`readlink`) and use that directory.
> Commands below that search `references/hig` (such as `grep -ril ... references/hig`) must
> search `~/.cache/superskills/apple-design/hig` instead.
>
> Before the first guideline lookup in a review, run
> `bash <this skill's directory>/scripts/fetch-hig.sh`. Never run `scripts/pull-hig.mjs`
> directly: without `--out` it writes into this skill's directory. `fetch-hig.sh` returns at
> once when the pages are under 90 days old; otherwise it downloads them (Node 18+, about 130
> requests to developer.apple.com). If it exits 1 and says the previous pages are intact, use
> the cached pages and mention that they could not be refreshed. Otherwise, if it fails, read
> `https://developer.apple.com/design/human-interface-guidelines/<page>` for each `<page>.md`
> you need, and say in the review that you used the live pages.
EOF
  # Upstream body without its frontmatter.
  awk 'f>=2 {print} /^---$/ {f++}' "$SRC/SKILL.md"
} > "$SKILL/SKILL.md"

echo "==> vendored $REV = $COMMIT"
[ -z "$EXTRA" ] || echo "note: upstream frontmatter keys not carried over: $(echo $EXTRA)"
echo "pull-hig.mjs sha256: $(sha256 "$SKILL/scripts/pull-hig.mjs")"
echo "next, deliberately:"
echo "  1. edit design-skills/apple-design/UPSTREAM: Pin and Script sha256 -> the values above"
echo "  2. edit PIN in tests/apple-design-vendor.bats"
echo "  3. re-vet: git diff design-skills/apple-design/scripts/pull-hig.mjs"
echo "  4. ./tests/run.sh"
