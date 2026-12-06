#!/usr/bin/env bash
# browser-tier.sh — pick which browser tier a QA or design render check uses.
#
# browser_tier_pick prints one token on stdout and the reason on stderr, and
# always returns 0 (the caller decides what "skipped" means). Order:
#   gstack           gstack browse binary is executable
#   devtools-mcp     the host has the chrome-devtools MCP
#   playwright       npx is present and Playwright resolves
#   browser-harness  only with explicit opt-in and the binary present
#   skipped          nothing usable
#
# Every probe is an environment variable so tests are hermetic:
#   SS_BROWSE_BIN             gstack browse binary (default: standard gstack path)
#   SS_HOST_HAS_DEVTOOLS_MCP  1 when the host has the chrome-devtools MCP
#   SS_NPX                    path to npx (default: npx on PATH)
#   SS_PLAYWRIGHT_OK          1/0 overrides the Playwright probe
#   SS_BROWSER_HARNESS_OPTIN  1 to allow browser-harness
#   SS_BROWSER_HARNESS_BIN    browser-harness binary (default: browser-harness on PATH)
# Unit-tested in tests/browser-tier.bats.

_bt_default_browse_bin() { printf '%s' "$HOME/.claude/skills/gstack/browse/dist/browse"; }

# _bt_playwright_ok <npx> — 0 when Playwright resolves without installing.
_bt_playwright_ok() {
  case "${SS_PLAYWRIGHT_OK:-}" in
    1) return 0 ;;
    0) return 1 ;;
  esac
  "$1" --no-install playwright --version >/dev/null 2>&1
}

browser_tier_pick() {
  local browse="${SS_BROWSE_BIN:-$(_bt_default_browse_bin)}"
  if [ -x "$browse" ] && [ ! -d "$browse" ]; then
    echo "gstack browse binary at $browse" >&2
    echo gstack
    return 0
  fi

  if [ "${SS_HOST_HAS_DEVTOOLS_MCP:-0}" = "1" ]; then
    echo "host has the chrome-devtools MCP" >&2
    echo devtools-mcp
    return 0
  fi

  local npx="${SS_NPX:-$(command -v npx 2>/dev/null || true)}"
  if [ -n "$npx" ] && [ -x "$npx" ] && _bt_playwright_ok "$npx"; then
    echo "npx and Playwright resolve ($npx)" >&2
    echo playwright
    return 0
  fi

  if [ "${SS_BROWSER_HARNESS_OPTIN:-0}" = "1" ]; then
    local harness="${SS_BROWSER_HARNESS_BIN:-$(command -v browser-harness 2>/dev/null || true)}"
    if [ -n "$harness" ] && [ -x "$harness" ]; then
      echo "browser-harness opted in ($harness)" >&2
      echo browser-harness
      return 0
    fi
    echo "browser-harness opted in but binary not found" >&2
  fi

  echo "no browser tier available" >&2
  echo skipped
  return 0
}
