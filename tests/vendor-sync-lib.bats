#!/usr/bin/env bats
# scripts/lib/vendor-sync-lib.sh: what the vendor syncs share. Copying a vetted
# commit by blob, pinning it, and the lock, cleanup and accept check around it.
# Hermetic: local repos under BATS_TEST_TMPDIR; odd trees are built with mktree.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)"
  LIB="$REPO_ROOT/scripts/lib/vendor-sync-lib.sh"
  source "$LIB"
  export SS_VETTED_DIR="$BATS_TEST_TMPDIR/vetted" SS_VET_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
  export TMPDIR="$BATS_TEST_TMPDIR/tmp"; mkdir -p "$TMPDIR"
  W="$BATS_TEST_TMPDIR/work"; git init -q -b main "$W"
  OUT="$BATS_TEST_TMPDIR/out"; mkdir "$OUT"
}

blob() { echo "$1" | git -C "$W" hash-object -w --stdin; }
# entry <mode> <type> <oid> <name> → one mktree line
entry() { printf '%s %s %s\t%s\n' "$@"; }
tree() { git -C "$W" mktree; }
commit() { git -C "$W" -c user.name=t -c user.email=t@t commit-tree -m c "$1"; }
all() { return 0; }
only_md() { case "$1" in *.md) return 0 ;; *) return 1 ;; esac; }
files_in() { ( cd "$1" && find . ! -type d | LC_ALL=C sort | tr '\n' ' ' ); }
# A commit with a plain file, an executable, a link and a nested file.
mixed() {
  local sub
  sub="$(entry 100644 blob "$(blob nested)" 'two words.md' | tree)"
  commit "$({ entry 100644 blob "$(blob plain)" a.md
              entry 100755 blob "$(blob run)" run.md
              entry 120000 blob "$(blob /etc/hosts)" link.md
              entry 100644 blob "$(blob code)" code.ts
              entry 040000 tree "$sub" sub; } | tree)"
}

# --- copy ---

@test "copy takes only selected regular files, by blob, and counts them" {
  sha="$(mixed)"
  vendor_sync_copy "$W" "$sha" "$OUT" only_md skip
  [ "$(files_in "$OUT")" = "./a.md ./sub/two words.md " ] || { files_in "$OUT"; return 1; }
  [ "$(cat "$OUT/sub/two words.md")" = nested ] || false
  [ "$VENDOR_SYNC_COUNT" -eq 2 ] || false
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "copy skips and names links, and executables under the skip policy" {
  sha="$(mixed)"
  run vendor_sync_copy "$W" "$sha" "$OUT" only_md skip
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"[skip] not a regular file: link.md"* ]] || false
  [[ "$output" == *"[skip] executable: run.md"* ]] || false
}

@test "copy keeps the executable bit under the keep policy" {
  sha="$(mixed)"
  vendor_sync_copy "$W" "$sha" "$OUT" only_md keep
  [ -x "$OUT/run.md" ] || false
  [ ! -x "$OUT/a.md" ] || false
  [ "$VENDOR_SYNC_COUNT" -eq 3 ]
}

@test "copy refuses an unknown exec policy" {
  run vendor_sync_copy "$W" "$(mixed)" "$OUT" all maybe
  [ "$status" -eq 2 ] || { echo "$output"; return 1; }
  [[ "$output" == *"exec policy must be keep or skip"* ]] || false
}

@test "copy dies on a path that climbs out or enters .git" {
  local name sub sha
  for name in .. .git .GIT; do
    sub="$(entry 100644 blob "$(blob x)" "$name" | tree)"
    sha="$(commit "$(entry 040000 tree "$sub" a | tree)")"
    run vendor_sync_copy "$W" "$sha" "$OUT" all skip
    [ "$status" -eq 1 ] || { echo "$name: $output"; return 1; }
    [[ "$output" == *"unsafe path upstream: a/$name"* ]] || { echo "$output"; return 1; }
    [ -z "$(files_in "$OUT")" ] || false
  done
}

@test "copy dies when two upstream paths land on one file" {
  sha="$(commit "$({ entry 100644 blob "$(blob one)" x.md
                     entry 100644 blob "$(blob two)" x.md; } | tree)")"
  run vendor_sync_copy "$W" "$sha" "$OUT" all skip
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"two upstream paths land on one file: x.md"* ]] || false
}

@test "copy fails when the commit cannot be listed" {
  run vendor_sync_copy "$W" 1111111111111111111111111111111111111111 "$OUT" all skip
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"cannot list 1111111111111111111111111111111111111111"* ]] || false
}

# --- staging ---

@test "stage gives an empty tree beside the vendor dir, removed on exit" {
  run /bin/bash -c 'set -euo pipefail; source "$1"
    vendor_sync_begin demo
    vendor_sync_stage "$2/a b/vendor" demo
    [ -d "$VENDOR_SYNC_OUT" ]
    [ -z "$(ls -A "$VENDOR_SYNC_OUT")" ]
    echo "$VENDOR_SYNC_OUT"' _ "$LIB" "$BATS_TEST_TMPDIR"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == "$BATS_TEST_TMPDIR/a b/.demo-sync."*/tree ]] || { echo "$output"; return 1; }
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/a b")" ]
}

# --- pin ---

@test "pin records the commit in VETTED" {
  sha="$(mixed)"
  vendor_sync_pin "$OUT" "$sha"
  [ "$(cat "$OUT/VETTED")" = "$sha" ]
}

@test "pin dies when upstream already put something named VETTED there, any case" {
  local name
  for name in VETTED vetted; do
    rm -rf "$OUT"; mkdir -p "$OUT/$name"
    run vendor_sync_pin "$OUT" "$(mixed)"
    [ "$status" -eq 1 ] || { echo "$name: $output"; return 1; }
    [[ "$output" == *"upstream ships a VETTED of its own"* ]] || { echo "$output"; return 1; }
  done
}

# --- accept, lock and cleanup ---

@test "the accept check passes nothing or the scanned head, and refuses another" {
  vendor_sync_accept_ok "" abc
  vendor_sync_accept_ok abc abc
  run vendor_sync_accept_ok abd abc
  [ "$status" -eq 1 ]
}

@test "begin locks, and exit removes the registered paths, the staged tree and the lock" {
  mkdir "$BATS_TEST_TMPDIR/a b" "$BATS_TEST_TMPDIR/staged"
  run /bin/bash -c 'set -euo pipefail; source "$1"
    export VET_GATE_STAGED=/nonexistent/inherited
    vendor_sync_begin demo
    [ -z "$VET_GATE_STAGED" ]
    [ -f "$SS_VET_STATE_DIR/locks/demo.lock" ]
    vendor_sync_cleanup_add "$2/a b"
    VET_GATE_STAGED="$2/staged"
    exit 7' _ "$LIB" "$BATS_TEST_TMPDIR"
  [ "$status" -eq 7 ] || { echo "$output"; return 1; }
  [ ! -e "$BATS_TEST_TMPDIR/a b" ] || false
  [ ! -e "$BATS_TEST_TMPDIR/staged" ] || false
  [ ! -e "$SS_VET_STATE_DIR/locks/demo.lock" ]
}

@test "begin fails while another process holds the lock" {
  mkdir -p "$SS_VET_STATE_DIR/locks"
  sleep 60 3>&- & other=$!
  echo "$other" > "$SS_VET_STATE_DIR/locks/demo.lock"
  run vendor_sync_begin demo
  kill "$other"; wait "$other" 2>/dev/null || true
  [ "$status" -eq 1 ]
}

# --- build and publish ---

@test "build stages a copy of the commit and publish pins it over the old snapshot" {
  sha="$(mixed)"
  V="$BATS_TEST_TMPDIR/vendor/snap"; mkdir -p "$V"; echo old > "$V/old.md"
  vendor_sync_build "$V" snap "$W" "$sha" only_md skip
  [ -f "$VENDOR_SYNC_OUT/a.md" ] || false
  [ -f "$V/old.md" ] || false
  vendor_sync_publish "$V" "$sha"
  [ "$(files_in "$V")" = "./VETTED ./a.md ./sub/two words.md " ] || { files_in "$V"; return 1; }
  [ "$(cat "$V/VETTED")" = "$sha" ]
}
