#!/usr/bin/env bats
# Unit tests for scripts/lib/browser-tier.sh. Hermetic: every probe is injected
# through SS_* variables, nothing touches the real gstack install or npx.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  # shellcheck source=/dev/null
  source "$REPO_ROOT/scripts/lib/browser-tier.sh"
  BIN="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$BIN"
  printf '#!/bin/sh\nexit 0\n' > "$BIN/browse"; chmod +x "$BIN/browse"
  printf '#!/bin/sh\nexit 0\n' > "$BIN/npx"; chmod +x "$BIN/npx"
  printf '#!/bin/sh\nexit 0\n' > "$BIN/harness"; chmod +x "$BIN/harness"
  # Default: nothing available.
  export SS_BROWSE_BIN="$BIN/missing-browse"
  export SS_HOST_HAS_DEVTOOLS_MCP=0
  export SS_NPX="$BIN/missing-npx"
  export SS_PLAYWRIGHT_OK=0
  unset SS_BROWSER_HARNESS_OPTIN
  export SS_BROWSER_HARNESS_BIN="$BIN/harness"
}

pick() { browser_tier_pick 2>"$BATS_TEST_TMPDIR/why"; }

@test "gstack tier when the browse binary is executable" {
  export SS_BROWSE_BIN="$BIN/browse"
  run pick
  [ "$status" -eq 0 ]
  [ "$output" = "gstack" ]
  [ -s "$BATS_TEST_TMPDIR/why" ]
}

@test "a non-executable browse binary is not gstack" {
  chmod -x "$BIN/browse"
  export SS_BROWSE_BIN="$BIN/browse"
  run pick
  [ "$output" = "skipped" ]
}

@test "devtools-mcp tier when the host has the MCP" {
  export SS_HOST_HAS_DEVTOOLS_MCP=1
  run pick
  [ "$output" = "devtools-mcp" ]
}

@test "playwright tier when npx exists and playwright resolves" {
  export SS_NPX="$BIN/npx" SS_PLAYWRIGHT_OK=1
  run pick
  [ "$output" = "playwright" ]
}

@test "playwright needs npx even when the probe says ok" {
  export SS_PLAYWRIGHT_OK=1
  run pick
  [ "$output" = "skipped" ]
}

@test "playwright is skipped when npx exists but playwright does not resolve" {
  export SS_NPX="$BIN/npx" SS_PLAYWRIGHT_OK=0
  run pick
  [ "$output" = "skipped" ]
}

@test "the default probe runs npx --no-install playwright --version and follows its exit status" {
  unset SS_PLAYWRIGHT_OK
  printf '#!/bin/sh\necho "$@" > "%s/args"\nexit 0\n' "$BATS_TEST_TMPDIR" > "$BIN/npx"
  export SS_NPX="$BIN/npx"
  run pick
  [ "$output" = "playwright" ]
  [ "$(cat "$BATS_TEST_TMPDIR/args")" = "--no-install playwright --version" ]
  printf '#!/bin/sh\nexit 1\n' > "$BIN/npx"
  run pick
  [ "$output" = "skipped" ]
}

@test "browser-harness tier only with opt-in and the binary" {
  export SS_BROWSER_HARNESS_OPTIN=1
  run pick
  [ "$output" = "browser-harness" ]
}

@test "browser-harness is never chosen without opt-in even when installed" {
  run pick
  [ "$output" = "skipped" ]
}

@test "opt-in without the harness binary is skipped" {
  export SS_BROWSER_HARNESS_OPTIN=1 SS_BROWSER_HARNESS_BIN="$BIN/nope"
  run pick
  [ "$output" = "skipped" ]
}

@test "gstack wins over every other tier" {
  export SS_BROWSE_BIN="$BIN/browse" SS_HOST_HAS_DEVTOOLS_MCP=1
  export SS_NPX="$BIN/npx" SS_PLAYWRIGHT_OK=1 SS_BROWSER_HARNESS_OPTIN=1
  run pick
  [ "$output" = "gstack" ]
}

@test "devtools-mcp beats playwright and harness" {
  export SS_HOST_HAS_DEVTOOLS_MCP=1 SS_NPX="$BIN/npx" SS_PLAYWRIGHT_OK=1 SS_BROWSER_HARNESS_OPTIN=1
  run pick
  [ "$output" = "devtools-mcp" ]
}

@test "playwright beats an opted-in harness" {
  export SS_NPX="$BIN/npx" SS_PLAYWRIGHT_OK=1 SS_BROWSER_HARNESS_OPTIN=1
  run pick
  [ "$output" = "playwright" ]
}

@test "skipped when nothing is available, exit 0, reason on stderr" {
  run pick
  [ "$status" -eq 0 ]
  [ "$output" = "skipped" ]
  [ -s "$BATS_TEST_TMPDIR/why" ]
}
