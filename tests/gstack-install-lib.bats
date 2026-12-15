#!/usr/bin/env bats
# Tests for scripts/lib/gstack-install-lib.sh — the gstack install state
# machine used by ./setup. Hermetic: a local bare git repo stands in for
# github.com/garrytan/gstack, and a fake vendor snapshot stands in for
# vendor/gstack. No network.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  source "$REPO_ROOT/scripts/lib/gstack-install-lib.sh"

  # Fake upstream: a bare repo whose working copy has VERSION + a setup script
  # that leaves a marker so tests can see gstack's own setup ran.
  WORK="$BATS_TEST_TMPDIR/upstream-work"
  mkdir -p "$WORK"
  echo "9.9.9.9" > "$WORK/VERSION"
  printf '#!/bin/sh\ntouch "$(dirname "$0")/.setup-ran"\n' > "$WORK/setup"; chmod +x "$WORK/setup"
  echo "# review" > "$WORK/SKILL.md"
  git -C "$WORK" init -q -b main
  git -C "$WORK" -c user.name=t -c user.email=t@t add -A
  git -C "$WORK" -c user.name=t -c user.email=t@t commit -qm init
  UPSTREAM="$BATS_TEST_TMPDIR/upstream.git"
  git clone -q --bare "$WORK" "$UPSTREAM"

  VENDOR="$BATS_TEST_TMPDIR/vendor/gstack"
  mkdir -p "$VENDOR"
  echo "1.15.0.0" > "$VENDOR/VERSION"
  printf '#!/bin/sh\ntouch "$(dirname "$0")/.vendor-setup-ran"\n' > "$VENDOR/setup"; chmod +x "$VENDOR/setup"

  DEST="$BATS_TEST_TMPDIR/skills/gstack"
  export GSTACK_CLONE_BACKOFF=0
}

@test "state: absent / partial / vendor / real" {
  [ "$(gstack_install_state "$DEST")" = "absent" ]
  mkdir -p "$DEST"; touch "$DEST/junk"
  [ "$(gstack_install_state "$DEST")" = "partial" ]
  echo "1.0" > "$DEST/VERSION"; touch "$DEST/.superskills-vendor-copy"
  [ "$(gstack_install_state "$DEST")" = "vendor" ]
  rm "$DEST/.superskills-vendor-copy"; mkdir "$DEST/.git"
  [ "$(gstack_install_state "$DEST")" = "real" ]
}

@test "ensure: clones for real when absent and runs gstack's setup" {
  run gstack_ensure "$DEST" "$VENDOR" "$UPSTREAM"
  [ "$status" -eq 0 ]
  [ -d "$DEST/.git" ]
  [ "$(cat "$DEST/VERSION")" = "9.9.9.9" ]
  [ -f "$DEST/.setup-ran" ]
  [ ! -f "$DEST/.superskills-vendor-copy" ]
  [[ "$output" == *"cloned"* ]] || false
}

@test "ensure: retries a failing clone before giving up" {
  export GSTACK_CLONE_ATTEMPTS=3
  run gstack_ensure "$DEST" "$VENDOR" "$BATS_TEST_TMPDIR/does-not-exist.git"
  [[ "$output" == *"attempt 3/3"* ]] || false
}

@test "ensure: falls back to the vendor copy when the clone fails, and marks it" {
  run gstack_ensure "$DEST" "$VENDOR" "$BATS_TEST_TMPDIR/does-not-exist.git"
  [ "$status" -eq 0 ]
  [ "$(cat "$DEST/VERSION")" = "1.15.0.0" ]
  [ -f "$DEST/.superskills-vendor-copy" ]
  [ -f "$DEST/.vendor-setup-ran" ]
  [ ! -d "$DEST/.git" ]
  [[ "$output" == *"vendor copy"* ]] || false
}

@test "ensure: a vendor-copy install is promoted to a real clone on the next run" {
  gstack_ensure "$DEST" "$VENDOR" "$BATS_TEST_TMPDIR/does-not-exist.git" >/dev/null
  [ "$(gstack_install_state "$DEST")" = "vendor" ]
  run gstack_ensure "$DEST" "$VENDOR" "$UPSTREAM"
  [ "$status" -eq 0 ]
  [ "$(gstack_install_state "$DEST")" = "real" ]
  [ "$(cat "$DEST/VERSION")" = "9.9.9.9" ]
  [ ! -f "$DEST/.superskills-vendor-copy" ]
  [[ "$output" == *"promot"* ]] || false
}

@test "ensure: a vendor-copy install stays put when the clone still fails" {
  gstack_ensure "$DEST" "$VENDOR" "$BATS_TEST_TMPDIR/does-not-exist.git" >/dev/null
  run gstack_ensure "$DEST" "$VENDOR" "$BATS_TEST_TMPDIR/does-not-exist.git"
  [ "$status" -eq 0 ]
  [ "$(gstack_install_state "$DEST")" = "vendor" ]
  [ "$(cat "$DEST/VERSION")" = "1.15.0.0" ]
  [[ "$output" == *"still on the vendor copy"* ]] || false
}

@test "ensure: a partial (broken) install is moved aside, not nested into" {
  mkdir -p "$DEST"; touch "$DEST/leftover"
  run gstack_ensure "$DEST" "$VENDOR" "$UPSTREAM"
  [ "$status" -eq 0 ]
  [ -d "$DEST/.git" ]
  [ ! -e "$DEST/leftover" ]
  [ ! -e "$DEST/gstack" ]
  ls -d "$BATS_TEST_TMPDIR/skills/gstack.broken-"* >/dev/null
}

@test "ensure: a real install is left alone" {
  gstack_ensure "$DEST" "$VENDOR" "$UPSTREAM" >/dev/null
  rm "$DEST/.setup-ran"
  run gstack_ensure "$DEST" "$VENDOR" "$UPSTREAM"
  [ "$status" -eq 0 ]
  [ ! -f "$DEST/.setup-ran" ]
  [[ "$output" == *"already installed"* ]] || false
}

@test "ensure: never leaves a half-cloned directory behind on failure" {
  run gstack_ensure "$DEST" "$VENDOR" "$BATS_TEST_TMPDIR/does-not-exist.git"
  [ ! -d "$DEST/.git" ]
  [ -z "$(ls -d "$BATS_TEST_TMPDIR"/skills/gstack.clone-* 2>/dev/null)" ]
}

@test "ensure: reports an error when both clone and vendor copy are unavailable" {
  run gstack_ensure "$DEST" "$BATS_TEST_TMPDIR/no-vendor" "$BATS_TEST_TMPDIR/does-not-exist.git"
  [ "$status" -ne 0 ]
  [ ! -e "$DEST" ]
  [[ "$output" == *"not installed"* ]] || false
}

# A fake gstack with packs: gstack-config stores skill_includes in a file and
# the opt-in manifest lists design-review and browse (review is core).
_fake_packs_gstack() {
  mkdir -p "$DEST/bin" "$DEST/packs"
  cat > "$DEST/bin/gstack-config" <<'CFG'
#!/bin/sh
f="$(dirname "$0")/../.includes"
case "$1" in
  get) cat "$f" 2>/dev/null || true ;;
  set) printf '%s' "$3" > "$f"; printf '%s' "${GSTACK_SETUP_RUNNING:-}" > "$f.setup-running" ;;
esac
CFG
  chmod +x "$DEST/bin/gstack-config"
  printf '{"skills": [\n  {"name": "design-review", "pack": "design"},\n  {"name": "browse", "pack": "browser"}\n]}\n' > "$DEST/packs/opt-in-manifest.json"
}

@test "keep skills: saves the opt-in slice names, skips core names, keeps existing includes" {
  _fake_packs_gstack
  printf 'digital-twin' > "$DEST/.includes"
  GSTACK_KEEP_SKILLS="review qa design-review browse" run gstack_keep_skills "$DEST"
  [ "$status" -eq 0 ]
  [ "$(cat "$DEST/.includes")" = "digital-twin,design-review,browse" ]
  [ "$(cat "$DEST/.includes.setup-running")" = "1" ]
  [[ "$output" == *"design-review browse"* ]] || false
}

@test "keep skills: a second run changes nothing and says nothing" {
  _fake_packs_gstack
  printf 'browse,design-review' > "$DEST/.includes"
  GSTACK_KEEP_SKILLS="design-review browse" run gstack_keep_skills "$DEST"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  [ ! -f "$DEST/.includes.setup-running" ]
}

@test "keep skills: a gstack without packs, or no slice, is left alone" {
  mkdir -p "$DEST"
  GSTACK_KEEP_SKILLS="design-review" run gstack_keep_skills "$DEST"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  _fake_packs_gstack
  GSTACK_KEEP_SKILLS="" run gstack_keep_skills "$DEST"
  [ "$status" -eq 0 ]
  [ ! -f "$DEST/.includes" ]
}

@test "keep skills: a refused save warns and is never fatal" {
  _fake_packs_gstack
  printf '#!/bin/sh\n[ "$1" = get ] && exit 0\nexit 1\n' > "$DEST/bin/gstack-config"
  GSTACK_KEEP_SKILLS="browse" run gstack_keep_skills "$DEST"
  [ "$status" -eq 0 ]
  [[ "$output" == *"[warn]"* ]] || false
}

@test "ensure: a fresh clone saves the slice before gstack's own setup runs" {
  printf '#!/bin/sh\nd="$(dirname "$0")"; cp "$d/.includes" "$d/.includes-at-setup" 2>/dev/null; touch "$d/.setup-ran"\n' > "$WORK/setup"
  mkdir -p "$WORK/bin" "$WORK/packs"
  printf '#!/bin/sh\nf="$(dirname "$0")/../.includes"\ncase "$1" in get) cat "$f" 2>/dev/null || true ;; set) printf "%%s" "$3" > "$f" ;; esac\n' > "$WORK/bin/gstack-config"
  chmod +x "$WORK/bin/gstack-config"
  printf '{"skills": [{"name": "design-review"}]}\n' > "$WORK/packs/opt-in-manifest.json"
  git -C "$WORK" -c user.name=t -c user.email=t@t add -A
  git -C "$WORK" -c user.name=t -c user.email=t@t commit -qm packs
  rm -rf "$UPSTREAM"; git clone -q --bare "$WORK" "$UPSTREAM"
  GSTACK_KEEP_SKILLS="review design-review" run gstack_ensure "$DEST" "$VENDOR" "$UPSTREAM"
  [ "$status" -eq 0 ]
  [ "$(cat "$DEST/.includes-at-setup")" = "design-review" ]
}
