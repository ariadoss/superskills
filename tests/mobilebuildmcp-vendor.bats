#!/usr/bin/env bats
# Provenance pins for the docs-and-skills snapshot of MobileBuildMCP
# (vendor/mobilebuildmcp). The snapshot is a reference, not the runtime.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  VENDOR="$REPO_ROOT/vendor/mobilebuildmcp"
}

@test "the snapshot records URL, commit pin, license, role and refresh command" {
  grep -qF 'https://github.com/getsentry/MobileBuildMCP' "$VENDOR/UPSTREAM" || false
  grep -qF 'd13ff0c707b0681769cf31da0eb42c4f94ceafff' "$VENDOR/UPSTREAM" || false
  grep -qF 'MIT' "$VENDOR/UPSTREAM" || false
  grep -qF 'NOT the runtime' "$VENDOR/UPSTREAM" || false
  grep -qF 'npm install -g mobilebuildmcp@2.7.1' "$VENDOR/UPSTREAM" || false
  grep -qF 'MOBILEBUILDMCP_SENTRY_DISABLED' "$VENDOR/UPSTREAM" || false
  grep -qF 'scripts/sync-mobilebuildmcp.sh' "$VENDOR/UPSTREAM" || false
}

@test "the vendored tree matches the pin and ships its license, with no source or .git" {
  [ -f "$VENDOR/LICENSE" ] || { echo "missing LICENSE"; return 1; }
  grep -qF '"version": "2.7.1"' "$VENDOR/package.json" || false
  [ -f "$VENDOR/skills/mobilebuildmcp/SKILL.md" ] || { echo "missing skill"; return 1; }
  [ ! -e "$VENDOR/.git" ] || { echo ".git must not be vendored"; return 1; }
  [ ! -e "$VENDOR/src" ] || { echo "src/ must not be vendored (docs and skills only)"; return 1; }
}

@test "the sync script refuses to run without an explicit --rev" {
  run "$REPO_ROOT/scripts/sync-mobilebuildmcp.sh"
  [ "$status" -ne 0 ]
  [[ "$output" == *"--rev is required"* ]] || false
}
