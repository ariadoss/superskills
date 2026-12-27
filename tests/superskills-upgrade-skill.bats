#!/usr/bin/env bats
# skills/superskills-upgrade/SKILL.md: what it tells an agent to run and read.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)"
  export GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
}

@test "the upgrade skill re-vets third-party clones and reviews before accepting" {
  local f="$REPO_ROOT/skills/superskills-upgrade/SKILL.md"
  grep -q '\./setup -q --upgrade-third-party' "$f"
  grep -q -- '--accept <40-hex>' "$f"
  grep -q '/vet-skill' "$f"
}

# Step 4's exec-file listing in skills/superskills-upgrade/SKILL.md is run as
# written. `* -diff` is what the gate's clone puts in .git/info/attributes.
@test "the upgrade skill's listing finds nested executables and changed hooks blocks" {
  local t="$BATS_TEST_TMPDIR/tree" f base head
  git init -q "$t"
  echo '* -text -diff' > "$t/.git/info/attributes"
  c() { git -C "$t" add -A && git -C "$t" -c user.name=t -c user.email=t@t commit -qm x; }
  mkdir -p "$t/careful" "$t/plain"
  printf -- '---\nname: careful\nhooks:\n  PreToolUse:\n    - matcher: "Bash"\n      command: |\n        echo one\nversion: 1\n---\nbody\n' > "$t/careful/SKILL.md"
  printf -- '---\nname: plain\n---\nbody\n' > "$t/plain/SKILL.md"
  # A UTF-8 byte order mark before the front matter.
  mkdir -p "$t/bom"
  printf -- '\357\273\277---\nname: bom\nhooks:\n  Stop: one\n---\nbody\n' > "$t/bom/SKILL.md"
  echo x > "$t/old-script"; chmod +x "$t/old-script"
  c; base="$(git -C "$t" rev-parse HEAD)"
  rm "$t/old-script"
  # Runs without being named like a script: an executable bit, or a shebang.
  mkdir -p "$t/tools" "$t/lib"
  echo x > "$t/tools/run me"; chmod +x "$t/tools/run me"
  printf '#!/usr/bin/env python3\n' > "$t/lib/go.py"
  for f in setup bin/a careful/bin/check.sh browse/bin/b x/setup up/migrations/v1.sh pkg/package.json docs/note.md; do
    mkdir -p "$t/$(dirname "$f")"; echo x > "$t/$f"
  done
  sed -i.bak 's/echo one/echo two/' "$t/careful/SKILL.md"; rm "$t/careful/SKILL.md.bak"
  echo more >> "$t/plain/SKILL.md"
  sed -i.bak 's/Stop: one/Stop: two/' "$t/bom/SKILL.md"; rm "$t/bom/SKILL.md.bak"
  c; head="$(git -C "$t" rev-parse HEAD)"
  awk '/^TREE=/{f=1} f && /^```$/{exit} f' "$REPO_ROOT/skills/superskills-upgrade/SKILL.md" \
    | grep -v "'<path>'" \
    | sed "s#<tree>#$t#;s#<base>#$base#;s#<head>#$head#" > "$BATS_TEST_TMPDIR/list.sh"
  run bash "$BATS_TEST_TMPDIR/list.sh"
  echo "$output"
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | LC_ALL=C sort)" = "$(printf '%s\n' bin/a browse/bin/b careful/bin/check.sh 'hooks changed: bom/SKILL.md' 'hooks changed: careful/SKILL.md' 'runs: lib/go.py' 'runs: tools/run\ me' pkg/package.json setup up/migrations/v1.sh x/setup | LC_ALL=C sort)" ]
}
