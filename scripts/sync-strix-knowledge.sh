#!/usr/bin/env bash
# sync-strix-knowledge.sh — deliberately refresh vendor/strix-knowledge to a
# new upstream tag.
#
# What is vendored: ONLY the knowledge markdown from Strix's skills/ tree:
# technique playbooks (one per vulnerability class, plus frameworks, protocols,
# technologies, tooling, recon, cloud, and the analysis/verification rubrics)
# and a few orchestration docs (the top-level README, scan_modes/ and
# coordination/) that describe Strix's own agent flow rather than a technique.
# NONE of Strix's agent, runtime, LLM-routing or tooling CODE is taken. The
# files are read by skills/pentest Mode 1 as technique references for THIS
# session's model; they are never executed and Strix itself is never installed
# or run. vendor/strix-knowledge/UPSTREAM records this.
#
# Like sync-shannon.sh, this is the drift guard: an upstream release changes
# nothing until a maintainer runs this on purpose. There is no automatic
# upgrade path, by design.
#
# What it does:
#   1. Refuse unless --tag is given, and unless the working tree has no
#      uncommitted changes under vendor/strix-knowledge (nothing is lost).
#   2. Shallow-clone that tag, copy ONLY strix/skills/**.md into skills/ here
#      (dropping __init__.py and .gitkeep), copy LICENSE, regenerate UPSTREAM
#      and INDEX.md.
#   3. Remind — never run — ./tests/run.sh (tests/strix-knowledge-vendor.bats
#      pins the facts skills/pentest Mode 1 relies on).
#
# --regenerate skips the clone and copy: it rewrites only UPSTREAM and
# INDEX.md from the tree already vendored, reusing the Upstream/Tag/Commit
# recorded in UPSTREAM. No network. Use it after changing the text this script
# writes; tests/strix-knowledge-vendor.bats runs it to prove the committed
# files are exactly its output.
#
# Usage: scripts/sync-strix-knowledge.sh --tag v1.9.0 [--repo-url <url>] [--force]
#        scripts/sync-strix-knowledge.sh --regenerate
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VENDOR="$REPO_ROOT/vendor/strix-knowledge"
REPO_URL="https://github.com/usestrix/strix"
TAG=""

die() { echo "error: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --tag) TAG="${2:?}"; shift 2 ;;
    --repo-url) REPO_URL="${2:?}"; shift 2 ;;
    --force) FORCE=1; shift ;;
    --regenerate) REGENERATE=1; shift ;;
    *) die "unknown flag: $1 (usage: sync-strix-knowledge.sh --tag <tag> [--repo-url <url>] [--force] | --regenerate)" ;;
  esac
done

# Orchestration docs describe Strix's own agent flow, not a technique: the
# top-level files (README.md) plus everything under these directories. Every
# other vendored file is a technique playbook.
ORCHESTRATION_DIRS="scan_modes coordination"

md_count() { find "$@" -name '*.md' | wc -l | tr -d ' '; }

# write_metadata: (re)write UPSTREAM and INDEX.md for the tree at $VENDOR from
# REPO_URL, TAG, REV and DATE. The one author of both files.
write_metadata() {
  local count orch play d
  count="$(md_count "$VENDOR/skills")"
  orch="$(find "$VENDOR/skills" -maxdepth 1 -name '*.md' | wc -l | tr -d ' ')"
  for d in $ORCHESTRATION_DIRS; do
    [ -d "$VENDOR/skills/$d" ] || continue
    orch=$((orch + $(md_count "$VENDOR/skills/$d")))
  done
  play=$((count - orch))
  PLAYBOOKS="$play"

  cat > "$VENDOR/UPSTREAM" <<EOF
Upstream:   $REPO_URL
Tag:        $TAG
Commit:     $REV ($DATE)
License:    Apache-2.0 (see LICENSE; the knowledge markdown is vendored
            unmodified). Upstream path: strix/skills/ -> skills/ here.
Scope:      KNOWLEDGE FILES ONLY. This is the $count-file knowledge library
            from Strix's skills/ tree: $play technique playbooks plus $orch orchestration docs.
            The playbooks cover one vulnerability class each, plus frameworks,
            protocols, technologies, tooling, recon, cloud and the
            analysis/verification rubrics; the orchestration docs (the
            top-level README, scan_modes/ and coordination/) describe Strix's
            own agent flow. NONE of Strix's agent, runtime, LLM-routing or
            tooling CODE is vendored — the files here are read by
            skills/pentest Mode 1 as technique references for THIS session's
            model, never executed, and Strix itself is not installed or run.
            The upstream __init__.py and .gitkeep files are intentionally dropped.
Refresh:    scripts/sync-strix-knowledge.sh --tag <new-tag>   (deliberate, never auto)
Contract:   tests/strix-knowledge-vendor.bats pins the facts skills/pentest
            Mode 1 relies on; it fails when a refresh drops a referenced
            playbook or lets runtime code leak into the snapshot.
EOF

  echo "==> regenerating INDEX.md"
  VENDOR="$VENDOR" PLAY="$play" ORCH="$orch" TAG="$TAG" python3 - <<'PY'
import os, re
base=os.environ["VENDOR"]; tag=os.environ["TAG"]
play=os.environ["PLAY"]; orch=os.environ["ORCH"]
root=os.path.join(base,"skills")
def desc(p):
    t=open(p,encoding="utf-8").read()
    m=re.match(r"^---\n(.*?)\n---", t, re.S)
    if not m: return None
    d=re.search(r"^description:\s*(.+)$", m.group(1), re.M)
    return d.group(1).strip().strip('"') if d else None
cats={}
for dp,_,fs in os.walk(root):
    for f in sorted(fs):
        if not f.endswith(".md"): continue
        p=os.path.join(dp,f)
        rel=os.path.relpath(p, base)
        cat=os.path.relpath(dp, root)
        cat="(top)" if cat=="." else cat
        cats.setdefault(cat,[]).append((desc(p), rel))
hdr=[
 "# Strix knowledge library — index",
 "",
 "Auto-generated by `scripts/sync-strix-knowledge.sh`. Do not edit by hand.",
 "",
 f"Vendored from Strix {tag} (Apache-2.0, see `UPSTREAM`): {play} technique",
 f"playbooks plus {orch} orchestration docs (the top-level README, `scan_modes/`",
 "and `coordination/`, which describe Strix's own agent flow). `skills/pentest`",
 "Mode 1 reads these as references for this session's model; they are never",
 "executed and Strix itself is not installed.",
 "",
]
body=[]
for cat in sorted(cats):
    body.append(f"## {cat}"); body.append("")
    for d, rel in cats[cat]:
        body.append(f"- `{rel}`" + (f" — {d}" if d else ""))
    body.append("")
open(os.path.join(base,"INDEX.md"),"w",encoding="utf-8").write("\n".join(hdr+body)+"\n")
PY
}

if [ -n "${REGENERATE:-}" ]; then
  [ -z "$TAG" ] || die "--regenerate reuses the vendored tag; do not pass --tag with it"
  [ -f "$VENDOR/UPSTREAM" ] || die "--regenerate needs an existing $VENDOR/UPSTREAM"
  REPO_URL="$(sed -n 's/^Upstream:[[:space:]]*//p' "$VENDOR/UPSTREAM" | head -1)"
  TAG="$(sed -n 's/^Tag:[[:space:]]*//p' "$VENDOR/UPSTREAM" | head -1)"
  COMMIT_LINE="$(sed -n 's/^Commit:[[:space:]]*//p' "$VENDOR/UPSTREAM" | head -1)"
  REV="${COMMIT_LINE%% *}"
  DATE="$(printf '%s' "$COMMIT_LINE" | sed -n 's/.*(\(.*\)).*/\1/p')"
  [ -n "$REPO_URL" ] && [ -n "$TAG" ] && [ -n "$REV" ] && [ -n "$DATE" ] \
    || die "could not read Upstream/Tag/Commit from $VENDOR/UPSTREAM"
  write_metadata
  echo "==> regenerated UPSTREAM and INDEX.md for $TAG ($PLAYBOOKS playbooks; knowledge files untouched)"
  exit 0
fi

[ -n "$TAG" ] || die "a --tag is required: upgrades are deliberate, never 'latest'"

if [ -n "$(git -C "$REPO_ROOT" status --porcelain -- vendor/strix-knowledge 2>/dev/null)" ]; then
  die "vendor/strix-knowledge has uncommitted changes; commit or stash them first"
fi

TMP="$(mktemp -d "${TMPDIR:-/tmp}/strix-sync.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

echo "==> cloning $REPO_URL at $TAG"
# '--' keeps a dash-prefixed --repo-url value a positional URL, never a git option.
git -c core.hooksPath=/dev/null clone --quiet --depth 1 --branch "$TAG" --no-tags -- "$REPO_URL" "$TMP/strix" \
  || die "clone failed (does tag $TAG exist upstream?)"
REV="$(git -C "$TMP/strix" rev-parse HEAD)"
DATE="$(git -C "$TMP/strix" log -1 --format=%ad --date=short)"

SRC="$TMP/strix/strix/skills"
[ -d "$SRC" ] || die "upstream layout changed: no strix/skills/ at $TAG (expected the knowledge tree there)"

# Tags are mutable upstream: the same tag resolving to a different commit than
# the vendored pin means the label moved — a deliberate refresh must say so.
if [ -z "${FORCE:-}" ] && [ -f "$VENDOR/UPSTREAM" ]; then
  PRIOR_TAG="$(sed -n 's/^Tag:[[:space:]]*//p' "$VENDOR/UPSTREAM" | head -1)"
  PRIOR_REV="$(sed -n 's/^Commit:[[:space:]]*//p' "$VENDOR/UPSTREAM" | head -1 | cut -d' ' -f1)"
  if [ "$TAG" = "$PRIOR_TAG" ] && [ -n "$PRIOR_REV" ] && [ "$REV" != "$PRIOR_REV" ]; then
    die "tag $TAG moved: vendored pin is $PRIOR_REV, upstream now resolves to $REV — pass --force to accept, or pin the new commit deliberately"
  fi
fi

echo "==> swapping knowledge tree (markdown only)"
rm -rf "$VENDOR"
mkdir -p "$VENDOR/skills"
# Copy only the knowledge markdown, mirroring the upstream subdir layout.
( cd "$SRC" && find . -name '*.md' -print0 | while IFS= read -r -d '' f; do
    mkdir -p "$VENDOR/skills/$(dirname "$f")"
    cp "$f" "$VENDOR/skills/$f"
  done )
cp "$TMP/strix/LICENSE" "$VENDOR/LICENSE" || die "upstream LICENSE missing"

# Fail loudly if any non-knowledge file slipped in (e.g. upstream started
# shipping .py beside the playbooks and the glob above let it through).
LEAK="$(find "$VENDOR/skills" -type f ! -name '*.md' | head -1 || true)"
[ -z "$LEAK" ] || die "non-markdown leaked into the snapshot: $LEAK"

write_metadata

echo "==> vendored $PLAYBOOKS playbooks from $TAG ($REV)"
echo "next, deliberately:"
echo "  1. ./tests/run.sh    # tests/strix-knowledge-vendor.bats must stay green"
echo "  2. if upstream added/renamed a playbook class skills/pentest Mode 1 maps,"
echo "     update the tier->playbook table in skills/pentest/SKILL.md"
