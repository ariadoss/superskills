#!/usr/bin/env bats
# Provenance for the in-tree copy of dickwu/apple-design-skill. Only the MIT
# parts are vendored; Apple's pages are downloaded per machine (fetch-hig.sh).

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  SKILL="$REPO_ROOT/design-skills/apple-design"
  PIN=f3379aca87f2c25ce934a121aefc7c1d2e8b0cdb
}

sha256() {
  if command -v shasum >/dev/null 2>&1; then shasum -a 256 "$1"; else sha256sum "$1"; fi | cut -d' ' -f1
}

@test "UPSTREAM records URL, pin, script hash, the license split and the refresh command" {
  grep -qF 'https://github.com/dickwu/apple-design-skill' "$SKILL/UPSTREAM" || false
  grep -qF "$PIN" "$SKILL/UPSTREAM" || false
  grep -qF 'MIT' "$SKILL/UPSTREAM" || false
  grep -qF "Apple's copyright" "$SKILL/UPSTREAM" || false
  grep -qF 'scripts/sync-apple-design.sh' "$SKILL/UPSTREAM" || false
}

@test "the skill ships exactly the allowlisted files: no Apple pages, no lookup table" {
  expected="LICENSE
SKILL.md
UPSTREAM
references/code-audit.md
references/cross-platform.md
references/heritage.md
references/liquid-glass.md
scripts/fetch-hig.sh
scripts/pull-hig.mjs"
  actual="$(cd "$SKILL" && git ls-files | LC_ALL=C sort)"
  [ "$actual" = "$expected" ] || { echo "tracked files differ:"; diff <(echo "$expected") <(echo "$actual"); return 1; }
}

@test "the downloader matches the hash pinned in UPSTREAM" {
  pinned="$(sed -n 's/^Script sha256: *//p' "$SKILL/UPSTREAM")"
  [ -n "$pinned" ]
  [ "$(sha256 "$SKILL/scripts/pull-hig.mjs")" = "$pinned" ]
}

@test "SKILL.md names the upstream, the cache and the fetch command" {
  grep -q '^name: apple-design$' "$SKILL/SKILL.md"
  grep -qF "upstream: https://github.com/dickwu/apple-design-skill/tree/$PIN" "$SKILL/SKILL.md" || false
  grep -qF '~/.cache/superskills/apple-design/' "$SKILL/SKILL.md" || false
  grep -qF 'scripts/fetch-hig.sh' "$SKILL/SKILL.md" || false
  [ "$(grep -c '^---$' "$SKILL/SKILL.md")" -ge 2 ]
}

@test "the local block keeps its Markdown code spans and the never-run-directly rule" {
  # Guards the sync script's heredoc: an unquoted one runs backticks as commands.
  grep -qF '(`readlink`)' "$SKILL/SKILL.md" || false
  grep -qF 'some hosts link only `SKILL.md`' "$SKILL/SKILL.md" || false
  grep -qF 'Never run `scripts/pull-hig.mjs`' "$SKILL/SKILL.md" || false
}

@test "git refuses Apple pages written inside the skill dir" {
  git -C "$REPO_ROOT" check-ignore -q design-skills/apple-design/references/hig/color.md
  git -C "$REPO_ROOT" check-ignore -q design-skills/apple-design/references/hig-lookup.md
}

@test "the sync script refuses to run without an explicit --rev" {
  run "$REPO_ROOT/scripts/sync-apple-design.sh"
  [ "$status" -ne 0 ]
  [[ "$output" == *"--rev is required"* ]] || false
}
