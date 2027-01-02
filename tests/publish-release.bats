#!/usr/bin/env bats
# scripts/publish-release.sh: tag VERSION and publish its GitHub release.
# Hermetic: a throwaway git repo with a bare "origin", and a stub gh on PATH
# that records what it was asked to do. No network.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  SCRIPT="$REPO_ROOT/scripts/publish-release.sh"
  W="$BATS_TEST_TMPDIR/work"
  git init -q --bare "$BATS_TEST_TMPDIR/origin.git"
  git init -q "$W"
  git -C "$W" config user.name t; git -C "$W" config user.email t@example.com
  git -C "$W" remote add origin "$BATS_TEST_TMPDIR/origin.git"
  commit "first"; git -C "$W" tag -a v1.0.0 -m 1.0.0
  commit "fix the parser"; commit "add the exporter"
  echo 1.1.0 > "$W/VERSION"; git -C "$W" add VERSION; git -C "$W" commit -qm "release 1.1.0"
  git -C "$W" push -q origin HEAD:main v1.0.0

  # Stub gh: "release view" fails unless the tag is listed in $RELEASED;
  # "release create" logs its arguments and the notes it was given.
  STUB="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUB"
  export GH_LOG="$BATS_TEST_TMPDIR/gh.log" RELEASED=""
  cat > "$STUB/gh" <<'SH'
#!/usr/bin/env bash
if [ "$1 $2" = "release view" ]; then
  case " $RELEASED " in *" $3 "*) exit 0 ;; *) exit 1 ;; esac
fi
if [ "$1 $2" = "release create" ]; then
  echo "create $*" >> "$GH_LOG"
  while [ $# -gt 0 ]; do [ "$1" = "--notes-file" ] && cat "$2" >> "$GH_LOG"; shift; done
  exit 0
fi
exit 2
SH
  chmod +x "$STUB/gh"
  export PATH="$STUB:$PATH"
}

commit() { echo "$1" >> "$W/log.txt"; git -C "$W" add log.txt; git -C "$W" commit -qm "$1"; }

@test "with no argument it tags VERSION at HEAD, pushes the tag, and releases it as latest" {
  run bash -c "cd '$W' && bash '$SCRIPT'"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(git -C "$W" rev-parse v1.1.0^{commit})" = "$(git -C "$W" rev-parse HEAD)" ] || false
  [ "$(git -C "$W" cat-file -t v1.1.0)" = tag ] || { echo "tag is not annotated"; return 1; }
  git --git-dir="$BATS_TEST_TMPDIR/origin.git" rev-parse -q --verify refs/tags/v1.1.0 >/dev/null || { echo "tag not pushed"; return 1; }
  grep -q -- "create release create v1.1.0 .*--latest --notes-file" "$GH_LOG" || { cat "$GH_LOG"; return 1; }
}

@test "release notes list the commits since the previous tag, and nothing older" {
  run bash -c "cd '$W' && bash '$SCRIPT'"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -qx -- "- fix the parser" "$GH_LOG" || { cat "$GH_LOG"; return 1; }
  grep -qx -- "- add the exporter" "$GH_LOG" || { cat "$GH_LOG"; return 1; }
  ! grep -qx -- "- first" "$GH_LOG" || { echo "a commit from before v1.0.0 leaked in"; return 1; }
}

@test "an already-published release is left alone" {
  git -C "$W" tag -a v1.1.0 -m 1.1.0
  export RELEASED="v1.1.0"
  run bash -c "cd '$W' && bash '$SCRIPT'"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -s "$GH_LOG" ] || { echo "it created a release twice"; cat "$GH_LOG"; return 1; }
  [[ "$output" == *"already released"* ]] || false
}

@test "backfilling an older tag does not mark it latest" {
  git -C "$W" tag -a v1.1.0 -m 1.1.0
  run bash -c "cd '$W' && bash '$SCRIPT' v1.0.0"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q -- "create release create v1.0.0 .*--latest=false" "$GH_LOG" || { cat "$GH_LOG"; return 1; }
}

@test "a named tag that does not exist fails instead of tagging HEAD" {
  run bash -c "cd '$W' && bash '$SCRIPT' v9.9.9"
  [ "$status" -ne 0 ] || false
  ! git -C "$W" rev-parse -q --verify refs/tags/v9.9.9 >/dev/null || { echo "it invented the tag"; return 1; }
}

@test "the release workflow runs the script only on a VERSION change to main" {
  wf="$REPO_ROOT/.github/workflows/release.yml"
  grep -q 'branches: \[main\]' "$wf" || false
  grep -q 'paths: \[VERSION\]' "$wf" || false
  grep -q 'contents: write' "$wf" || false
  grep -q 'scripts/publish-release.sh' "$wf" || false
  grep -q 'scripts/publish-fundraising-export.sh' "$wf" || false
  grep -q 'FUNDRAISING_DEPLOY_KEY' "$wf" || false
}
