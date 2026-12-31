#!/usr/bin/env bats
# ./setup --git-hooks / --qa-gate: the git pre-push dispatcher (secret scan plus
# optional QA gate) installed into a user's repo. Hermetic: temp HOME, temp repos.
# Secret values are assembled at runtime so this file never holds a whole key.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
  export GIT_CONFIG_NOSYSTEM=1
  ORIGIN="$BATS_TEST_TMPDIR/o.git"; WORK="$BATS_TEST_TMPDIR/w"
  git init -q --bare "$ORIGIN"; git clone -q "$ORIGIN" "$WORK" 2>/dev/null
  git -C "$WORK" config user.email t@example.com; git -C "$WORK" config user.name t
  git -C "$WORK" checkout -q -b main
  git -C "$WORK" commit -q --allow-empty -m seed
  git -C "$WORK" push -q origin main 2>/dev/null
  HOOK="$WORK/.git/hooks/pre-push"
}

need_gitleaks() { command -v gitleaks >/dev/null || skip "gitleaks not installed"; }
install_hooks() { bash "$REPO_ROOT/setup" --git-hooks "$WORK"; }
commit_file() {  # <path> <content>
  printf '%s\n' "$2" > "$WORK/$1"; git -C "$WORK" add "$1"; git -C "$WORK" commit -qm "$1"
}
commit_key() { commit_file "${1:-cfg.py}" "aws_key = \"AKIA$(printf %s QYLPMST7 ZXCVBNMA)\""; }
push() { git -C "$WORK" push origin "$@" 2>&1; }
remote_has() { git -C "$ORIGIN" rev-parse --verify -q "refs/heads/$1" >/dev/null; }
custom_hook() {  # an existing hook that logs its args and stdin
  cat > "$HOOK" <<H
#!/usr/bin/env bash
echo "args:\$1" >> "$BATS_TEST_TMPDIR/custom.log"
cat >> "$BATS_TEST_TMPDIR/custom.log"
exit \${CUSTOM_RC:-0}
H
  chmod +x "$HOOK"
}

# ── installing ────────────────────────────────────────────────────────────────

@test "--git-hooks installs an executable pre-push hook and runs no skill install" {
  run install_hooks
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [ -x "$HOOK" ] || false
  [ -z "$(ls -A "$HOME")" ] || false
}

@test "--git-hooks without a path exits 2" {
  run bash "$REPO_ROOT/setup" --git-hooks
  [ "$status" -eq 2 ] || false
}

@test "--git-hooks on a non-repo fails and says so" {
  run bash "$REPO_ROOT/setup" --git-hooks "$BATS_TEST_TMPDIR"
  [ "$status" -ne 0 ] || false
  [[ "$output" == *"not a git repo"* ]] || false
}

@test "an existing hook is kept, chained, and receives the same args and stdin" {
  custom_hook; cp "$HOOK" "$BATS_TEST_TMPDIR/orig"
  install_hooks
  cmp "$HOOK.chained" "$BATS_TEST_TMPDIR/orig"
  commit_file a.txt hello
  run push main
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  grep -q '^args:origin$' "$BATS_TEST_TMPDIR/custom.log"
  grep -q "^refs/heads/main $(git -C "$WORK" rev-parse HEAD) refs/heads/main " "$BATS_TEST_TMPDIR/custom.log"
}

@test "a failing chained hook still blocks the push" {
  custom_hook; install_hooks; commit_file a.txt hello
  CUSTOM_RC=1 run push main
  [ "$status" -ne 0 ] || false
}

@test "re-running the install is idempotent and does not chain itself" {
  custom_hook; install_hooks; cp "$HOOK.chained" "$BATS_TEST_TMPDIR/orig"
  install_hooks; install_hooks
  cmp "$HOOK.chained" "$BATS_TEST_TMPDIR/orig"
  [ ! -e "$HOOK.chained.chained" ] || false
}

@test "a foreign hook beside an existing chained one is never clobbered" {
  custom_hook; install_hooks
  printf '#!/bin/sh\necho newer\n' > "$HOOK"; cp "$HOOK" "$BATS_TEST_TMPDIR/newer"
  run install_hooks
  [ "$status" -ne 0 ] || false
  cmp "$HOOK" "$BATS_TEST_TMPDIR/newer"
  grep -q 'custom.log' "$HOOK.chained"
}

@test "a hooks dir inside the work tree (husky) is left alone" {
  mkdir -p "$WORK/.husky"; git -C "$WORK" config core.hooksPath .husky
  run install_hooks
  [ "$status" -ne 0 ] || false
  [[ "$output" == *"prepush-gate.sh"* ]] || false
  [ -z "$(ls -A "$WORK/.husky")" ] || false
}

@test "a shared hooks dir outside the repo (global core.hooksPath) is left alone" {
  mkdir -p "$BATS_TEST_TMPDIR/shared"
  git config --global core.hooksPath "$BATS_TEST_TMPDIR/shared"
  run install_hooks
  [ "$status" -ne 0 ] || false
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/shared")" ] || false
}

@test "install from a linked worktree lands in the shared hooks dir" {
  git -C "$WORK" worktree add -q "$BATS_TEST_TMPDIR/wt" -b side
  bash "$REPO_ROOT/setup" --git-hooks "$BATS_TEST_TMPDIR/wt"
  [ -x "$HOOK" ] || false
}

@test "a missing superskills checkout warns, and the chained hook still runs" {
  custom_hook; install_hooks
  sed -i.bak 's|^g=.*|g=/nonexistent/prepush-gate.sh|' "$HOOK"
  commit_file a.txt hello
  run push main
  [ "$status" -eq 0 ] || false
  [[ "$output" == *"missing"* ]] || false
  [ -s "$BATS_TEST_TMPDIR/custom.log" ] || false
}

# ── secret scan ───────────────────────────────────────────────────────────────

@test "blocks a push that carries a secret, without printing it" {
  need_gitleaks; install_hooks; commit_key
  run push main
  [ "$status" -ne 0 ] || false
  [[ "$output" == *"cfg.py"* ]] || false
  [[ "$output" != *"QYLPMST7"* ]] || false
}

@test "a new branch with no upstream is scanned" {
  need_gitleaks; install_hooks
  git -C "$WORK" checkout -q -b feature; commit_key
  run push feature
  [ "$status" -ne 0 ] || false
  ! remote_has feature || false
}

@test "a clean new branch with no upstream pushes, ignoring old secrets already on the remote" {
  need_gitleaks; commit_key; git -C "$WORK" push -q --no-verify origin main
  install_hooks
  git -C "$WORK" checkout -q -b feature; commit_file b.txt ok
  run push feature
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "the first push to a brand-new empty remote scans the history" {
  need_gitleaks; install_hooks; commit_key
  git init -q --bare "$BATS_TEST_TMPDIR/new.git"
  git -C "$WORK" remote add other "$BATS_TEST_TMPDIR/new.git"
  run git -C "$WORK" push other main
  [ "$status" -ne 0 ] || false
}

@test "a secret introduced while resolving a merge is caught" {
  need_gitleaks; install_hooks
  git -C "$WORK" checkout -q -b side; commit_file f side
  git -C "$WORK" checkout -q main; commit_file f main
  git -C "$WORK" merge side >/dev/null 2>&1 || true
  commit_key f
  run push main
  [ "$status" -ne 0 ] || false
}

@test "a force push over a remote commit this clone lacks is still scanned" {
  need_gitleaks; install_hooks
  git clone -q "$ORIGIN" "$BATS_TEST_TMPDIR/other" -b main
  git -C "$BATS_TEST_TMPDIR/other" -c user.email=t@e -c user.name=t commit -q --allow-empty -m theirs
  git -C "$BATS_TEST_TMPDIR/other" push -q origin main
  commit_key
  run push --force main
  [ "$status" -ne 0 ] || false
  [[ "$output" == *"cfg.py"* ]] || false
}

@test "deleting a remote branch is not blocked" {
  git -C "$WORK" push -q origin main:gone
  install_hooks
  run push --delete gone
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "SECRETS_PREPUSH=0 bypasses the scan" {
  need_gitleaks; install_hooks; commit_key
  SECRETS_PREPUSH=0 run push main
  [ "$status" -eq 0 ] || false
}

# ── bypasses: a key must not slip past on repo or user settings ──────────────

blocked_with_key() {  # the push of <ref> fails and names a finding
  run push "${1:-main}"
  [ "$status" -ne 0 ] || { echo "$output"; false; }
  [[ "$output" == *"aws-access-token"* ]] || { echo "$output"; false; }
}

@test "a .gitattributes that hides the diff does not hide the key" {
  need_gitleaks; install_hooks; commit_file .gitattributes '*.py -diff'; commit_key
  blocked_with_key
}

@test "a textconv driver does not replace what is scanned" {
  need_gitleaks; install_hooks; git -C "$WORK" config diff.x.textconv true
  commit_file .gitattributes '*.py diff=x'; commit_key
  blocked_with_key
}

@test "a key in a file with a NUL byte is found" {
  need_gitleaks; install_hooks
  printf 'a\0b\naws_key = "AKIA%s"\n' QYLPMST7ZXCVBNMA > "$WORK/blob.dat"
  git -C "$WORK" add blob.dat; git -C "$WORK" commit -qm bin
  blocked_with_key
}

@test "color.ui=always does not blind the scan" {
  need_gitleaks; install_hooks; git -C "$WORK" config color.ui always; commit_key
  blocked_with_key
}

@test "log.showroot=false does not hide a root commit" {
  need_gitleaks; install_hooks; git -C "$WORK" config log.showroot false
  git -C "$WORK" checkout -q --orphan other; commit_key
  blocked_with_key other
}

@test "a .gitleaksignore in the pushed repo is ignored" {
  need_gitleaks; install_hooks; commit_key
  printf '%s:cfg.py:aws-access-token:1\ncfg.py:aws-access-token:1\n' \
    "$(git -C "$WORK" rev-parse HEAD)" > "$WORK/.gitleaksignore"
  blocked_with_key
}

@test "a replace ref does not swap a clean commit in for the one being sent" {
  need_gitleaks; install_hooks; commit_key; bad="$(git -C "$WORK" rev-parse HEAD)"
  git -C "$WORK" checkout -q -b clean HEAD~1; commit_file cfg.py ok
  git -C "$WORK" replace "$bad" "$(git -C "$WORK" rev-parse HEAD)"
  git -C "$WORK" checkout -q main
  blocked_with_key
}

@test "a tag on a bare file or tree cannot be scanned, so it is refused" {
  need_gitleaks; install_hooks
  printf 'aws_key = "AKIA%s"\n' QYLPMST7ZXCVBNMA > "$BATS_TEST_TMPDIR/k"
  git -C "$WORK" tag blobtag "$(git -C "$WORK" hash-object -w "$BATS_TEST_TMPDIR/k")"
  run push blobtag
  [ "$status" -ne 0 ] || { echo "$output"; false; }
  ! git -C "$ORIGIN" rev-parse --verify -q refs/tags/blobtag || false
}

# ── coexistence with the suite-stamp gate ─────────────────────────────────────

suite() { (cd "$WORK" && bash "$REPO_ROOT/scripts/suite-stamp.sh" "$@"); }

@test "suite-stamp init after --git-hooks goes in the chained slot and is live" {
  install_hooks; suite init true
  grep -qF "superskills suite gate" "$HOOK.chained"
  run suite status
  [[ "$output" == *"push gate: installed"* ]] || { echo "$output"; false; }
  commit_file a.txt hello
  run push main
  [ "$status" -ne 0 ] || false
  [[ "$output" == *"whole suite"* ]] || false
}

@test "--git-hooks after suite-stamp init chains the suite gate and keeps it live" {
  suite init true; install_hooks
  run suite status
  [[ "$output" == *"push gate: installed"* ]] || { echo "$output"; false; }
  commit_file a.txt hello
  run push main
  [ "$status" -ne 0 ] || false
}
