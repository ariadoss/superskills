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
#   2. Shallow-clone that tag and put strix/skills/ and LICENSE through the vet
#      gate (scripts/lib/vet-gate-lib.sh), diffed against the commit pinned in
#      UPSTREAM. A hold changes nothing here.
#   3. Copy ONLY strix/skills/**.md into skills/ here (dropping __init__.py and
#      .gitkeep) and LICENSE, by blob from the scanned commit, and regenerate
#      UPSTREAM and INDEX.md.
#   4. Remind — never run — ./tests/run.sh (tests/strix-knowledge-vendor.bats
#      pins the facts skills/pentest Mode 1 relies on).
#
# --regenerate skips the clone and copy: it rewrites only UPSTREAM and
# INDEX.md from the tree already vendored, reusing the Upstream/Tag/Commit
# recorded in UPSTREAM. No network. Use it after changing the text this script
# writes; tests/strix-knowledge-vendor.bats runs it to prove the committed
# files are exactly its output.
#
# Usage: scripts/sync-strix-knowledge.sh --tag v1.9.0 [--repo-url <url>] [--force]
#        [--accept-findings <sha>]   accept a reviewed hold of exactly that commit
#        scripts/sync-strix-knowledge.sh --regenerate
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd -P)"
VENDOR="$REPO_ROOT/vendor/strix-knowledge"
REPO_URL="https://github.com/usestrix/strix"
TAG=""
ACCEPT=""
NAME="strix-knowledge"

die() { echo "error: $*" >&2; exit 1; }

while [ $# -gt 0 ]; do
  case "$1" in
    --tag) TAG="${2:?}"; shift 2 ;;
    --repo-url) REPO_URL="${2:?}"; shift 2 ;;
    --force) FORCE=1; shift ;;
    --regenerate) REGENERATE=1; shift ;;
    --accept-findings)
      [[ "${2:-}" =~ ^[0-9a-f]{40}$ ]] || die "--accept-findings takes the 40-hex commit that was reviewed"
      ACCEPT="$2"; shift 2 ;;
    *) die "unknown flag: $1 (usage: sync-strix-knowledge.sh --tag <tag> [--repo-url <url>] [--force] [--accept-findings <sha>] | --regenerate)" ;;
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

{ [ "$TAG" != HEAD ] && [[ ! "$TAG" =~ ^[0-9a-f]{40}$ ]]; } || die "--tag $TAG is not a tag"

# Sourced only past --regenerate, which clones and copies nothing.
# shellcheck source=lib/vet-gate-lib.sh
source "$REPO_ROOT/scripts/lib/vet-gate-lib.sh"
# Only the flag accepts a hold, never a value left in the environment.
export SS_VET_ACCEPT="$ACCEPT"

TMP=""
BUILD=""
cleanup() {
  rm -rf ${TMP:+"$TMP"} ${BUILD:+"$BUILD"}
  vet_gate_unlock "$NAME"
}
vet_gate_lock "$NAME" || die "another sync is running; nothing changed"
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP
TMP="$(mktemp -d "${TMPDIR:-/tmp}/strix-sync.XXXXXX")"
CLONE="$TMP/strix"
tree_git() { vet_gate_git -C "$CLONE" "$@"; }

echo "==> cloning $REPO_URL at $TAG"
vet_gate_clone "$REPO_URL" "$CLONE" && vet_gate_checkout "$CLONE" "$TAG" \
  || die "clone failed (does tag $TAG exist upstream?)"
REV="$(tree_git rev-parse HEAD)"
DATE="$(tree_git log -1 --format=%ad --date=short)"

# A tree, so a strix/skills that became a symlink is refused too.
[ "$(tree_git cat-file -t "$REV:strix/skills" 2>/dev/null)" = tree ] \
  || die "upstream layout changed: no strix/skills/ at $TAG (expected the knowledge tree there)"

PRIOR_TAG=""
PRIOR_REV=""
if [ -f "$VENDOR/UPSTREAM" ]; then
  PRIOR_TAG="$(sed -n 's/^Tag:[[:space:]]*//p' "$VENDOR/UPSTREAM" | head -1)"
  PRIOR_REV="$(sed -n 's/^Commit:[[:space:]]*//p' "$VENDOR/UPSTREAM" | head -1 | cut -d' ' -f1)"
fi

# Tags are mutable upstream: the same tag resolving to a different commit than
# the vendored pin means the label moved — a deliberate refresh must say so.
if [ -z "${FORCE:-}" ] && [ "$TAG" = "$PRIOR_TAG" ] && [ -n "$PRIOR_REV" ] && [ "$REV" != "$PRIOR_REV" ]; then
  die "tag $TAG moved: vendored pin is $PRIOR_REV, upstream now resolves to $REV — pass --force to accept, or pin the new commit deliberately"
fi

# Only what is copied is scanned, against the pin; with no pin, all of it.
BASE="${PRIOR_REV:--}"
vet_gate_fetch_base "$CLONE" "$BASE"
REPORT="$(vet_gate_report_path "$NAME")"
rc=0
vet_gate_check "$NAME" "$CLONE" "$BASE" "$REPORT" strix/skills/ LICENSE || rc=$?
HEAD_SHA="$(vet_gate_report_head "$REPORT")" || die "the gate reported no commit; see $REPORT"
[ -z "$ACCEPT" ] || [ "$ACCEPT" = "$HEAD_SHA" ] \
  || die "--accept-findings $ACCEPT is not the scanned commit $HEAD_SHA"
[ "$rc" -eq 0 ] || die "held at $HEAD_SHA; vendor/strix-knowledge is unchanged"

# Copy from the scanned commit's blobs, never from the checkout: a link in the
# work tree cannot pull in a file the gate did not see. Built beside the vendor
# dir so a failed copy changes nothing and the swap is a rename. One level down,
# because mktemp makes owner-only directories.
mkdir -p "$(dirname "$VENDOR")"
BUILD="$(mktemp -d "$(dirname "$VENDOR")/.strix-sync.XXXXXX")"
OUT="$BUILD/tree"
mkdir -p "$OUT/skills"
tree_git ls-tree -r -z --full-tree "$HEAD_SHA" > "$TMP/list"
while IFS= read -r -d '' entry; do
  meta="${entry%%$'\t'*}"
  path="${entry#*$'\t'}"
  case "$path" in
    LICENSE) dest="LICENSE" ;;
    strix/skills/*.md) dest="skills/${path#strix/skills/}" ;;
    *) continue ;;
  esac
  case "/$path/" in
    *//*|*/./*|*/../*|*/.[gG][iI][tT]/*) die "unsafe path upstream: $path" ;;
  esac
  case "$meta" in
    "100644 blob "*) ;;
    "100755 blob "*) echo "  [skip] executable: $path"; continue ;;
    *) echo "  [skip] not a regular file: $path"; continue ;;
  esac
  [ ! -e "$OUT/$dest" ] || die "two upstream paths land on one file: $path"
  mkdir -p "$OUT/$(dirname "$dest")"
  tree_git cat-file blob "${meta##* }" > "$OUT/$dest"
done < "$TMP/list"
[ -f "$OUT/LICENSE" ] || die "upstream LICENSE missing"

VENDOR="$OUT" write_metadata

echo "==> swapping knowledge tree (markdown only)"
rm -rf "$VENDOR"
mv "$OUT" "$VENDOR"

echo "==> vendored $PLAYBOOKS playbooks from $TAG ($REV)"
echo "next, deliberately:"
echo "  1. ./tests/run.sh    # tests/strix-knowledge-vendor.bats must stay green"
echo "  2. if upstream added/renamed a playbook class skills/pentest Mode 1 maps,"
echo "     update the tier->playbook table in skills/pentest/SKILL.md"
