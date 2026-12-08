#!/usr/bin/env bats
# Unit tests for scripts/check-upstream-drift.sh — the periodic "should we
# upgrade the vendored pentest tools?" check that /daily-qa runs. Hermetic:
# pure functions are exercised with fixture text; the network helpers are
# stubbed. No real HOME, no network.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  # shellcheck source=../../scripts/check-upstream-drift.sh
  source "$REPO_ROOT/scripts/check-upstream-drift.sh"
}

LSREMOTE_FIXTURE="$(cat <<'EOF'
3d1a3c75f82d96d0614b74e463d2be101b7804f1	refs/tags/v3.3.0
4be4853fd3110a4097ad8b87dd611b07ed163ce9	refs/tags/v3.2.0^{}
25b90b0611f15ab945e051dfee8ae78600d3a002	refs/tags/v3.3.0
9dcc8b4ae456a1e3a0216295216e3c3509c4dc7c	refs/tags/v1.0.0^{}
a14c7944d87b30ed7bfecd4bad06562e24002b01	refs/heads/main
f4809e3c5f87bc4b053f279f315772907235aaad	refs/tags/v1.0.0
deadbeef	refs/tags/nightly
EOF
)"

@test "latest stable tag ignores peeled ^{} lines, branches, and non-semver tags" {
  run cwdrift_latest_tag "$LSREMOTE_FIXTURE"
  [ "$status" -eq 0 ] || false
  [ "$output" = "v3.3.0" ] || { echo "got: $output"; return 1; }
}

@test "latest stable tag picks the HIGHEST semver, not the last line" {
  local shuffled="$(printf 'x	refs/tags/v1.9.0\nx	refs/tags/v1.10.0\n')"
  run cwdrift_latest_tag "$shuffled"
  [ "$output" = "v1.10.0" ] || { echo "got: $output"; return 1; }
}

@test "an empty or tagless remote yields no tag without failing" {
  run cwdrift_latest_tag "x	refs/heads/main"
  [ "$status" -eq 0 ] || false
  [ -z "$output" ] || { echo "expected nothing, got: $output"; return 1; }
}

@test "UPSTREAM fields parse: Tag for shannon, Pin for clearwing" {
  UP="$BATS_TEST_TMPDIR/UPSTREAM"
  cat > "$UP" <<'EOF'
Upstream:   https://github.com/KeygraphHQ/shannon
Tag:        v3.3.0
Commit:     327c10fd90a6186a9f035b4b6ddb5bbba1839e92 (2026-09-21)
EOF
  run cwdrift_field "$UP" "Tag"
  [ "$output" = "v3.3.0" ] || false
  run cwdrift_field "$UP" "Commit"
  case "$output" in
    327c10fd90a6186a9f035b4b6ddb5bbba1839e92*) : ;;
    *) echo "got: $output"; return 1 ;;
  esac
}

@test "shannon report: equal tags say up to date; newer upstream says upgrade with the exact command" {
  V="$BATS_TEST_TMPDIR/vendor-shannon"; mkdir -p "$V"
  printf 'Upstream:   https://github.com/KeygraphHQ/shannon\nTag:        v3.3.0\n' > "$V/UPSTREAM"
  run cwdrift_shannon_report "$V" "v3.3.0"
  grep -qF 'up to date' <<<"$output" || false
  run cwdrift_shannon_report "$V" "v3.4.0"
  grep -qF 'v3.4.0' <<<"$output" || false
  grep -qF 'sync-shannon.sh --tag v3.4.0' <<<"$output" || false
}

@test "strix-knowledge report: equal tags say up to date; newer upstream says upgrade with the exact command" {
  V="$BATS_TEST_TMPDIR/vendor-strix"; mkdir -p "$V"
  printf 'Upstream:   https://github.com/usestrix/strix\nTag:        v1.8.0\n' > "$V/UPSTREAM"
  run cwdrift_strix_report "$V" "v1.8.0"
  grep -qF 'up to date' <<<"$output" || false
  run cwdrift_strix_report "$V" "v1.9.0"
  grep -qF 'v1.9.0' <<<"$output" || false
  grep -qF 'sync-strix-knowledge.sh --tag v1.9.0' <<<"$output" || false
}

@test "clearwing report: pins compared by COMMIT, and runtime drift is called out separately from upstream drift" {
  V="$BATS_TEST_TMPDIR/vendor-cw"; mkdir -p "$V"
  printf 'Upstream:   https://github.com/Lazarus-AI/clearwing\nPin:        commit 88d3a8a41c22ad9c4d8aaf67bbf5489549740454 (2026-04-24)\n' > "$V/UPSTREAM"
  # Installed == pin, upstream HEAD moved: upgrade available, no runtime drift.
  run cwdrift_clearwing_report "$V" "88d3a8a41c22ad9c4d8aaf67bbf5489549740454" "48a7683c7cd5ddfe2209f123864a07be70d59fc7" "v1.0.0"
  grep -qF '48a7683' <<<"$output" || false
  grep -qF 'sync-clearwing.sh --rev' <<<"$output" || false
  # Installed != pin: the RUNNING tool no longer matches the verified snapshot.
  run cwdrift_clearwing_report "$V" "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" "48a7683c7cd5ddfe2209f123864a07be70d59fc7" "v1.0.0"
  grep -qF 'RUNTIME DRIFT' <<<"$output" || false
}

@test "offline is unverified, never 'up to date' — never infer success" {
  V="$BATS_TEST_TMPDIR/vendor-shannon"; mkdir -p "$V"
  printf 'Upstream:   https://github.com/KeygraphHQ/shannon\nTag:        v3.3.0\n' > "$V/UPSTREAM"
  run cwdrift_shannon_report "$V" ""
  grep -qF 'unverified' <<<"$output" || false
}

# --- cwdrift_main end to end, with a stub git on PATH (no network) ----------
# The stub answers the four ls-remote probes. With BARRIER set, each call
# blocks until all four probes have started, and gives up (printing nothing,
# like an offline probe) after ~5s: a sequential main can never pass it.

drift_stub_git() {
  BIN="$BATS_TEST_TMPDIR/bin"; mkdir -p "$BIN" "$BATS_TEST_TMPDIR/uv"
  cat > "$BIN/git" <<'STUB'
#!/usr/bin/env bash
if [ -n "${BARRIER:-}" ]; then
  mkdir -p "$BARRIER"; mktemp "$BARRIER/probe.XXXXXX" >/dev/null
  i=0
  while [ "$(ls "$BARRIER" | wc -l | tr -d ' ')" -lt 4 ]; do
    i=$((i + 1)); [ "$i" -le 50 ] || exit 1
    sleep 0.1
  done
fi
case "$*" in
  *shannon*) sleep 0.3; printf 'x\trefs/tags/v9.9.9\n' ;;   # finishes last
  *strix*) printf 'x\trefs/tags/v9.9.9\n' ;;
  *clearwing*HEAD*) printf 'abcdefabcdefabcdefabcdefabcdefabcdefabcd\tHEAD\n' ;;
  *clearwing*) printf 'x\trefs/tags/v9.9.9\n' ;;
  *) exit 128 ;;
esac
STUB
  chmod +x "$BIN/git"
}

DRIFT_ONLINE="== vendored-tool upstream drift (report-only; upgrades are deliberate, never automatic) ==
shannon: vendored v3.3.0, upstream latest v9.9.9 — upgrade available:
  scripts/sync-shannon.sh --tag v9.9.9 && ./tests/run.sh   # then shannon-agent-driven.sh prepare
strix-knowledge: vendored v1.8.0, upstream latest v9.9.9 — upgrade available:
  scripts/sync-strix-knowledge.sh --tag v9.9.9 && ./tests/run.sh
clearwing: installed unknown / vendored pin 88d3a8a4 (latest tag: v9.9.9)
  upstream HEAD abcdefab is AHEAD of the pin — upgrade available:
  scripts/sync-clearwing.sh --rev <commit-or-tag> && ./tests/run.sh"

DRIFT_OFFLINE="== vendored-tool upstream drift (report-only; upgrades are deliberate, never automatic) ==
shannon: vendored v3.3.0, upstream latest unverified (offline or no tags reachable) — not claimed up to date
strix-knowledge: vendored v1.8.0, upstream latest unverified (offline or no tags reachable) — not claimed up to date
clearwing: installed unknown / vendored pin 88d3a8a4 (latest tag: unverified)
  upstream HEAD unverified (offline?) — not claimed up to date"

@test "main runs the four network probes concurrently, and reports in a fixed order" {
  drift_stub_git
  run env PATH="$BIN:$PATH" UV_TOOL_DIR="$BATS_TEST_TMPDIR/uv" BARRIER="$BATS_TEST_TMPDIR/barrier" \
    bash "$REPO_ROOT/scripts/check-upstream-drift.sh"
  [ "$status" -eq 0 ] || false
  [ "$output" = "$DRIFT_ONLINE" ] || { echo "got:"; echo "$output"; return 1; }
}

@test "main offline: every probe failing reports unverified for each tool, exit 0" {
  drift_stub_git
  printf '#!/bin/sh\nexit 128\n' > "$BIN/git"
  run env PATH="$BIN:$PATH" UV_TOOL_DIR="$BATS_TEST_TMPDIR/uv" \
    bash "$REPO_ROOT/scripts/check-upstream-drift.sh"
  [ "$status" -eq 0 ] || false
  [ "$output" = "$DRIFT_OFFLINE" ] || { echo "got:"; echo "$output"; return 1; }
}

@test "main leaves no probe temp files behind" {
  drift_stub_git
  mkdir -p "$BATS_TEST_TMPDIR/t"
  run env PATH="$BIN:$PATH" UV_TOOL_DIR="$BATS_TEST_TMPDIR/uv" TMPDIR="$BATS_TEST_TMPDIR/t" \
    bash "$REPO_ROOT/scripts/check-upstream-drift.sh"
  [ "$status" -eq 0 ] || false
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/t")" ] || { ls -A "$BATS_TEST_TMPDIR/t"; return 1; }
}
