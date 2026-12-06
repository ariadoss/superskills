#!/usr/bin/env bats
# fetch-hig.sh downloads Apple's HIG pages for /apple-design into a per-machine
# cache, never into the repository. A fake `node` stands in for the downloader.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  WORK="$(mktemp -d "${BATS_TMPDIR:-/tmp}/fetch-hig.XXXXXX")"
  # A throwaway skill dir: the real script plus a stand-in curated guide.
  SKILL="$WORK/skill"
  mkdir -p "$SKILL/scripts" "$SKILL/references"
  cp "$REPO_ROOT/design-skills/apple-design/scripts/fetch-hig.sh" "$SKILL/scripts/"
  echo "# Liquid Glass" > "$SKILL/references/liquid-glass.md"
  export APPLE_HIG_CACHE="$WORK/cache"
  export FAKE_NODE_LOG="$WORK/node.log"
  BIN="$WORK/bin"; mkdir -p "$BIN"
  cat > "$BIN/node" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = "-p" ]; then echo "${FAKE_NODE_MAJOR:-22}"; exit 0; fi
echo "$*" >> "$FAKE_NODE_LOG"
# args: <script> --out <dir> --lookup <file>
mkdir -p "$3"
# A failing run dies after writing a truncated page, like a dropped connection.
if [ -n "${FAKE_NODE_FAIL:-}" ]; then echo "partial" > "$3/design-principles.md"; exit 1; fi
echo "# Design principles" > "$3/design-principles.md"
for i in $(seq 1 "${FAKE_NODE_PAGES:-120}"); do echo "# Page $i" > "$3/page-$i.md"; done
echo "# Lookup" > "$5"
EOF
  chmod +x "$BIN/node"
  export PATH="$BIN:$PATH"
}

teardown() { rm -rf "$WORK"; }

@test "downloads into the cache with explicit paths and copies the curated guide" {
  run bash "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -eq 0 ]
  grep -qF -- "--out $APPLE_HIG_CACHE/hig.new --lookup $APPLE_HIG_CACHE/hig-lookup.md.new" "$FAKE_NODE_LOG" || false
  [ -f "$APPLE_HIG_CACHE/hig/design-principles.md" ]
  [ -f "$APPLE_HIG_CACHE/hig-lookup.md" ]
  [ -f "$APPLE_HIG_CACHE/hig/liquid-glass.md" ]
  [ -f "$APPLE_HIG_CACHE/.pulled" ]
  [ ! -e "$APPLE_HIG_CACHE/hig.new" ]
  [ ! -e "$APPLE_HIG_CACHE/.lock" ]
  [ ! -e "$SKILL/references/hig" ] || { echo "wrote into the skill dir"; return 1; }
}

@test "a fresh cache is reused without running the downloader" {
  bash "$SKILL/scripts/fetch-hig.sh"
  rm -f "$FAKE_NODE_LOG"
  run bash "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"current"* ]] || false
  [ ! -e "$FAKE_NODE_LOG" ]
}

@test "a cache older than 90 days is downloaded again" {
  bash "$SKILL/scripts/fetch-hig.sh"
  rm -f "$FAKE_NODE_LOG"
  touch -t 202001010000 "$APPLE_HIG_CACHE/.pulled"
  run bash "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -eq 0 ]
  [ -s "$FAKE_NODE_LOG" ]
}

@test "--force downloads again even when fresh" {
  bash "$SKILL/scripts/fetch-hig.sh"
  rm -f "$FAKE_NODE_LOG"
  run bash "$SKILL/scripts/fetch-hig.sh" --force
  [ "$status" -eq 0 ]
  [ -s "$FAKE_NODE_LOG" ]
}

@test "a failed download leaves no freshness stamp" {
  FAKE_NODE_FAIL=1 run bash "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -ne 0 ]
  [ ! -e "$APPLE_HIG_CACHE/.pulled" ]
  [ ! -e "$APPLE_HIG_CACHE/.lock" ]
}

@test "a failed refresh keeps the previous pages intact" {
  bash "$SKILL/scripts/fetch-hig.sh"
  touch -t 202001010000 "$APPLE_HIG_CACHE/.pulled"
  FAKE_NODE_FAIL=1 run bash "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"intact"* ]] || false
  grep -qF "# Design principles" "$APPLE_HIG_CACHE/hig/design-principles.md"
  [ -f "$APPLE_HIG_CACHE/hig-lookup.md" ]
  [ ! -e "$APPLE_HIG_CACHE/hig.new" ]
}

@test "a download that exits 0 with too few pages is rejected and the old pages kept" {
  bash "$SKILL/scripts/fetch-hig.sh"
  FAKE_NODE_PAGES=5 run bash "$SKILL/scripts/fetch-hig.sh" --force
  [ "$status" -eq 1 ]
  [[ "$output" == *"only 6 pages"* ]] || false
  [ -f "$APPLE_HIG_CACHE/hig/page-120.md" ]
  [ ! -e "$APPLE_HIG_CACHE/hig.new" ]
}

@test "a second run waits for the first run's lock, then proceeds" {
  mkdir -p "$APPLE_HIG_CACHE/.lock"
  ( sleep 3; rmdir "$APPLE_HIG_CACHE/.lock" ) >/dev/null 2>&1 3>&- &
  start=$(date +%s)
  run bash "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -eq 0 ]
  [ $(( $(date +%s) - start )) -ge 2 ] || { echo "did not wait for the lock"; return 1; }
  [ -f "$APPLE_HIG_CACHE/.pulled" ]
  [ ! -e "$APPLE_HIG_CACHE/.lock" ]
}

@test "a cache path with spaces works" {
  export APPLE_HIG_CACHE="$WORK/with space/cache"
  run bash "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -eq 0 ]
  [ -f "$APPLE_HIG_CACHE/hig/design-principles.md" ]
  [ -f "$APPLE_HIG_CACHE/.pulled" ]
}

@test "a run killed mid-swap is repaired by the next run" {
  bash "$SKILL/scripts/fetch-hig.sh"
  # The state a kill between the two moves leaves: only the old copies remain.
  mv "$APPLE_HIG_CACHE/hig" "$APPLE_HIG_CACHE/hig.old"
  mv "$APPLE_HIG_CACHE/hig-lookup.md" "$APPLE_HIG_CACHE/hig-lookup.md.old"
  FAKE_NODE_FAIL=1 run bash "$SKILL/scripts/fetch-hig.sh" --force
  [ "$status" -eq 1 ]
  [[ "$output" == *"intact"* ]] || false
  grep -qF "# Design principles" "$APPLE_HIG_CACHE/hig/design-principles.md"
  [ -f "$APPLE_HIG_CACHE/hig-lookup.md" ]
}

@test "a first download that fails does not claim old pages are intact" {
  FAKE_NODE_FAIL=1 run bash "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -eq 1 ]
  [[ "$output" != *"intact"* ]] || false
  [[ "$output" == *"developer.apple.com"* ]] || false
}

@test "an unknown argument exits 64 without downloading" {
  run bash "$SKILL/scripts/fetch-hig.sh" --froce
  [ "$status" -eq 64 ]
  [ ! -e "$FAKE_NODE_LOG" ]
}

@test "a lock left by a killed run is cleared after 30 minutes" {
  mkdir -p "$APPLE_HIG_CACHE/.lock"
  touch -t 202001010000 "$APPLE_HIG_CACHE/.lock"
  run bash "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -eq 0 ]
  [ -f "$APPLE_HIG_CACHE/.pulled" ]
}

@test "without Node it exits 2 and points at the live pages" {
  # A PATH holding only what the script needs, so no system node is found.
  NONODE="$WORK/nonode"; mkdir -p "$NONODE"
  for t in dirname find; do ln -s "$(command -v "$t")" "$NONODE/$t"; done
  run env PATH="$NONODE" "$BASH" "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -eq 2 ]
  [[ "$output" == *"developer.apple.com/design/human-interface-guidelines"* ]] || false
}

@test "Node older than 18 exits 2" {
  FAKE_NODE_MAJOR=16 run bash "$SKILL/scripts/fetch-hig.sh"
  [ "$status" -eq 2 ]
  [[ "$output" == *"18"* ]] || false
}
