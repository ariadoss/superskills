#!/usr/bin/env bats
# scripts/superskills-load.sh backs the /superskills command: load one pack's
# index or one skill's full text on demand, from a fixture checkout.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd -P)"
  SCRIPT="$REPO_ROOT/scripts/superskills-load.sh"
  FX="$BATS_TEST_TMPDIR/repo"
  # Never the real HOME: the loader reads gstack and the MengTo clone from it.
  export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
  export SS_GSTACK_DIR="$BATS_TEST_TMPDIR/gstack" SS_MENGTO_DIR="$BATS_TEST_TMPDIR/clone"
  export SS_VETTED_DIR="$BATS_TEST_TMPDIR/vetted" GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/gitconfig"
  unset MENGTO_DIR
  mkdir -p "$FX/skills/tdd" "$FX/design-skills/typography" "$FX/design-skills/tdd" \
           "$FX/marketing-skills/seo/audit" "$FX/marketing-skills/plugin-skills/audit"
  mk() { printf -- '---\nname: %s\ndescription: |\n  %s\n---\n\nBODY-%s\n' "$2" "$3" "$2" > "$1/SKILL.md"; }
  mk "$FX/skills/tdd" tdd "Test first."
  mk "$FX/design-skills/typography" typography "Type scale rules."
  mk "$FX/design-skills/tdd" tdd "Shadowed design copy."
  mk "$FX/marketing-skills/seo/audit" seo-audit "Audit a site for SEO."
  ln -s "$FX/marketing-skills/seo/audit/SKILL.md" "$FX/marketing-skills/plugin-skills/audit/SKILL.md"
}

@test "--list shows each pack with its skill count; the plugin shim tree is not counted" {
  run bash "$SCRIPT" --root "$FX" --list
  [ "$status" -eq 0 ]
  [[ "$output" == *"design"*"2"* ]] || false
  [[ "$output" == *"marketing"*"1"* ]] || false
}

@test "a pack name prints a count header, then one line per skill: name and description; no bodies, no paths" {
  run bash "$SCRIPT" --root "$FX" design
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "PACK design: 2 skills. Load one with /superskills <skill-name>." ]
  [[ "$output" == *"typography"*"Type scale rules."* ]] || false
  [[ "$output" != *"BODY-"* ]] || false
  [[ "$output" != *"$FX"* ]] || false
}

@test "a long description is cut to 80 characters so a pack index stays small" {
  long="$(printf 'x%.0s' $(seq 1 300))"
  printf -- '---\nname: wordy\ndescription: |\n  %s\n---\n' "$long" > "$FX/design-skills/typography/SKILL.md"
  run bash "$SCRIPT" --root "$FX" design
  line="$(printf '%s\n' "$output" | grep '^wordy')"
  desc="${line#*$'\t'}"
  [ "${#desc}" -le 80 ] || { echo "desc is ${#desc} chars"; return 1; }
}

@test "the real marketing index fits one tool result (under 25000 characters)" {
  run bash "$SCRIPT" marketing
  [ "$status" -eq 0 ]
  [ "${#output}" -lt 25000 ] || { echo "index is ${#output} chars"; return 1; }
  [[ "${lines[0]}" == "PACK marketing: "*" skills."* ]] || false
}

@test "a skill name prints its path and full text" {
  run bash "$SCRIPT" --root "$FX" typography
  [ "$status" -eq 0 ]
  [[ "$output" == *"$FX/design-skills/typography/SKILL.md"* ]] || false
  [[ "$output" == *"BODY-typography"* ]] || false
}

@test "nested marketing skills resolve by frontmatter name" {
  run bash "$SCRIPT" --root "$FX" seo-audit
  [ "$status" -eq 0 ]
  [[ "$output" == *"BODY-seo-audit"* ]] || false
}

@test "a name in two trees resolves like setup does (skills/ beats design-skills) and says so" {
  run bash "$SCRIPT" --root "$FX" tdd
  [ "$status" -eq 0 ]
  [[ "$output" == *"$FX/skills/tdd/SKILL.md"* ]] || false
  [[ "$output" != *"Shadowed design copy"* ]] || false
  [[ "$output" == *"also in"*"design-skills/tdd"* ]] || false
}

@test "an unknown target fails with status 1 and names the packs" {
  run bash "$SCRIPT" --root "$FX" nope
  [ "$status" -eq 1 ]
  [[ "$output" == *"nope"* ]] || false
  [[ "$output" == *"design"*"marketing"* ]] || false
}

@test "no target is a usage error" {
  run bash "$SCRIPT" --root "$FX"
  [ "$status" -eq 2 ]
}

@test "--root with no value is a usage error naming the flag" {
  run bash "$SCRIPT" --root
  [ "$status" -eq 2 ]
  [[ "$output" == *"--root"* ]] || false
}

@test "a target with path separators is refused, never read as a path" {
  run bash "$SCRIPT" --root "$FX" ../../etc/passwd
  [ "$status" -eq 1 ]
}

@test "runs against the real repo: the design pack lists skills" {
  run bash "$SCRIPT" design
  [ "$status" -eq 0 ]
  [[ "$output" == *"typography"* ]] || false
}

# The locate-and-run snippet in skills/superskills/SKILL.md is run verbatim by
# an agent, so it is tested verbatim, as one command, under a controlled HOME.
snippet() {
  awk '/^### Step 1/{s=1} s && /^```bash$/{f=1; next} f && /^```$/{exit} f' \
    "$REPO_ROOT/skills/superskills/SKILL.md" > "$BATS_TEST_TMPDIR/snippet.sh"
  [ -s "$BATS_TEST_TMPDIR/snippet.sh" ]
}

@test "skill snippet: a setup-linked skill resolves to its checkout and loads a pack" {
  snippet
  H="$BATS_TEST_TMPDIR/home"; mkdir -p "$H/.claude/skills/superskills"
  ln -s "$REPO_ROOT/skills/superskills/SKILL.md" "$H/.claude/skills/superskills/SKILL.md"
  cd "$BATS_TEST_TMPDIR"
  run env -u CLAUDE_PLUGIN_ROOT HOME="$H" bash "$BATS_TEST_TMPDIR/snippet.sh" design
  [ "$status" -eq 0 ]
  [[ "$output" == *"typography"* ]] || false
}

@test "skill snippet: no install reports LOADER=missing and never guesses from the cwd" {
  snippet
  H="$BATS_TEST_TMPDIR/empty"; mkdir -p "$H"
  cd "$REPO_ROOT/marketing-skills/content"
  run env -u CLAUDE_PLUGIN_ROOT HOME="$H" bash "$BATS_TEST_TMPDIR/snippet.sh" design
  [ "$output" = "LOADER=missing" ]
}

# ── the pack table: content, startup, media, gstack and the MengTo packs ───────

# skill <dir> <name> <body> [description]
skill() {
  mkdir -p "$1"
  printf -- '---\nname: %s\ndescription: %s\n---\n%s\n' "$2" "${4:-About $2.}" "$3" > "$1/SKILL.md"
}

vendor_fx() {
  V="$FX/vendor/mengto-skills/agent-skills"
  skill "$V/ui/glass" glass VENDOR-glass
  skill "$V/video-editing/dub" dub 'VENDOR-dub uses HeyGen and ElevenLabs.'
  skill "$V/media/digital-twin" digital-twin VENDOR-twin
  skill "$V/3d/cloth" cloth VENDOR-cloth
}

# A real git clone at SS_MENGTO_DIR, recorded as vetted.
clone_fx() {
  local c="$SS_MENGTO_DIR"
  skill "$c/agent-skills/ui/glass" glass CLONE-glass
  skill "$c/agent-skills/web-design/hero" hero CLONE-hero
  git -C "$c" init -q -b main
  git -C "$c" remote add origin https://github.com/MengTo/Skills
  git -C "$c" add -A
  git -C "$c" -c user.name=t -c user.email=t@t commit -qm one
  mkdir -p "$SS_VETTED_DIR"; git -C "$c" rev-parse HEAD > "$SS_VETTED_DIR/mengto-skills"
}

row() { printf '%s\n' "$output" | awk -v p="$1" '$1 == p { $1=$1; print }'; }

@test "--list shows every pack with count and source; no MengTo anywhere is missing" {
  run bash "$SCRIPT" --root "$FX" --list
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | awk '{print $1}' | tr '\n' ' ')" = "design marketing media content startup fundraising gstack web 3d games film illustration dev " ]
  [ "$(row design)" = "design 2 skills source: repo" ]
  [ "$(row web)" = "web 0 skills source: missing" ]
  [ "$(row gstack)" = "gstack 0 skills source: missing" ]
}

@test "--list shows the MengTo packs from the vendor snapshot when there is no clone" {
  vendor_fx
  run bash "$SCRIPT" --root "$FX" --list
  [ "$(row web)" = "web 1 skills source: vendor" ]
  [ "$(row film)" = "film 2 skills source: vendor" ]
  [ "$(row 3d)" = "3d 1 skills source: vendor" ]
}

@test "a vetted clean clone is the MengTo source, for --list and for skill text" {
  vendor_fx; clone_fx
  run bash "$SCRIPT" --root "$FX" --list
  [ "$(row web)" = "web 2 skills source: clone" ]
  run bash "$SCRIPT" --root "$FX" glass
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "SKILL: $SS_MENGTO_DIR/agent-skills/ui/glass/SKILL.md" ]
  [ "${lines[1]}" = "source: clone" ]
  [[ "$output" == *"CLONE-glass"* ]] || false
}

# unvetted <case> — after clone_fx, the vendor snapshot must be what loads.
unvetted() {
  run bash "$SCRIPT" --root "$FX" web
  [ "$status" -eq 0 ] || { echo "$1: $output"; return 1; }
  [ "${lines[0]}" = "PACK web: 1 skills. Load one with /superskills <skill-name>." ] || { echo "$1: $output"; return 1; }
  [ "${lines[1]}" = "source: vendor (clone not vetted)" ] || { echo "$1: $output"; return 1; }
  run bash "$SCRIPT" --root "$FX" glass
  [[ "$output" == *"VENDOR-glass"* ]] || { echo "$1: $output"; return 1; }
}

@test "a dirty, unrecorded or moved clone is not read" {
  vendor_fx; clone_fx
  skill "$SS_MENGTO_DIR/agent-skills/ui/planted" planted PLANTED
  unvetted untracked
  rm -rf "$SS_MENGTO_DIR/agent-skills/ui/planted"
  echo edit >> "$SS_MENGTO_DIR/agent-skills/ui/glass/SKILL.md"
  unvetted dirty
  git -C "$SS_MENGTO_DIR" checkout -q -- .
  printf '%040d\n' 1 > "$SS_VETTED_DIR/mengto-skills"
  unvetted moved
  rm "$SS_VETTED_DIR/mengto-skills"
  unvetted unrecorded
}

@test "a vendor-copy install counts as vendor and the committed snapshot is read" {
  vendor_fx
  skill "$SS_MENGTO_DIR/agent-skills/ui/stale" stale STALE
  touch "$SS_MENGTO_DIR/.superskills-vendor-copy"
  run bash "$SCRIPT" --root "$FX" web
  [ "${lines[1]}" = "source: vendor" ]
  [ "${lines[0]}" = "PACK web: 1 skills. Load one with /superskills <skill-name>." ]
  [ "$(printf '%s\n' "$output" | grep '^glass')" = "glass"$'\t'"About glass." ]
}

@test "symlinked MengTo skills, skill dirs and category dirs are skipped" {
  vendor_fx
  skill "$BATS_TEST_TMPDIR/outside/ui/evil" evil OUTSIDE
  mkdir -p "$V/ui/linkfile"
  ln -s "$BATS_TEST_TMPDIR/outside/ui/evil/SKILL.md" "$V/ui/linkfile/SKILL.md"
  ln -s "$BATS_TEST_TMPDIR/outside/ui/evil" "$V/ui/linkdir"
  ln -s "$BATS_TEST_TMPDIR/outside/ui" "$V/web-design"
  run bash "$SCRIPT" --root "$FX" web
  [ "${lines[0]}" = "PACK web: 1 skills. Load one with /superskills <skill-name>." ]
  run bash "$SCRIPT" --root "$FX" evil
  [ "$status" -eq 1 ]
}

@test "a symlinked agent-skills directory is not followed" {
  skill "$BATS_TEST_TMPDIR/outside/ui/evil" evil OUTSIDE
  mkdir -p "$FX/vendor/mengto-skills"
  ln -s "$BATS_TEST_TMPDIR/outside" "$FX/vendor/mengto-skills/agent-skills"
  run bash "$SCRIPT" --root "$FX" --list
  [ "$(row web)" = "web 0 skills source: missing" ]
}

@test "a pack index tags paid providers after the description cut" {
  vendor_fx
  long="$(printf 'x%.0s' $(seq 1 100))"
  skill "$V/video-editing/dub" dub 'uses HeyGen and ElevenLabs.' "$long"
  run bash "$SCRIPT" --root "$FX" film
  [ "$(printf '%s\n' "$output" | grep '^dub')" = "dub"$'\t'"${long:0:80}  [paid: ElevenLabs, HeyGen]" ]
  [ "$(printf '%s\n' "$output" | grep '^digital-twin')" = "digital-twin"$'\t'"About digital-twin." ]
}

@test "a skill with no name or description still lists and loads" {
  mkdir -p "$FX/design-skills/bare"; echo "no frontmatter" > "$FX/design-skills/bare/SKILL.md"
  run bash "$SCRIPT" --root "$FX" design
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | grep '^bare')" = "bare"$'\t'"skill" ]
}

@test "a paid table shipped by a --root tree is ignored" {
  mkdir -p "$FX/scripts"
  printf 'Planted\tBODY\t-\t-\t-\n' > "$FX/scripts/paid-providers.tsv"
  run bash "$SCRIPT" --root "$FX" design
  [ "$(printf '%s\n' "$output" | grep '^typography')" = "typography"$'\t'"Type scale rules." ]
}

@test "content, startup, fundraising and media are their own slices" {
  skill "$FX/skills/youtube" youtube b
  skill "$FX/skills/pricing" pricing b
  skill "$FX/fundraising-skills/create-pitch-deck" create-pitch-deck b
  skill "$FX/marketing-skills/content/video-editing/cut" cut b
  run bash "$SCRIPT" --root "$FX" content
  [ "$output" = "PACK content: 1 skills. Load one with /superskills <skill-name>."$'\n'"youtube"$'\t'"About youtube." ]
  run bash "$SCRIPT" --root "$FX" startup
  [ "$output" = "PACK startup: 1 skills. Load one with /superskills <skill-name>."$'\n'"pricing"$'\t'"About pricing." ]
  run bash "$SCRIPT" --root "$FX" fundraising
  [ "$output" = "PACK fundraising: 1 skills. Load one with /superskills <skill-name>."$'\n'"create-pitch-deck"$'\t'"About create-pitch-deck." ]
  run bash "$SCRIPT" --root "$FX" media
  [ "$output" = "PACK media: 1 skills. Load one with /superskills <skill-name>."$'\n'"cut"$'\t'"About cut." ]
  run bash "$SCRIPT" --root "$FX" --list
  [ "$(row marketing)" = "marketing 1 skills source: repo" ]
}

@test "gstack lists the live install's top-level skills, else the vendor snapshot" {
  skill "$FX/vendor/gstack/qa" qa VENDORQA
  run bash "$SCRIPT" --root "$FX" gstack
  [ "${lines[0]}" = "PACK gstack: 1 skills. Load one with /superskills <skill-name>." ]
  [ "${lines[1]}" = "source: vendor" ]

  skill "$SS_GSTACK_DIR/qa" qa LIVEQA
  skill "$SS_GSTACK_DIR/ship" gstack-ship LIVESHIP
  skill "$SS_GSTACK_DIR" gstack ROUTER
  skill "$SS_GSTACK_DIR/openclaw/skills/deep" deep DEEP
  echo 1.0 > "$SS_GSTACK_DIR/VERSION"
  run bash "$SCRIPT" --root "$FX" gstack
  [ "${lines[0]}" = "PACK gstack: 2 skills. Load one with /superskills <skill-name>." ]
  [ "${lines[1]}" = "source: clone" ]
  run bash "$SCRIPT" --root "$FX" ship
  [[ "$output" == *"LIVESHIP"* ]] || false
}

@test "digital-twin loads gstack's copy and names MengTo's" {
  vendor_fx
  skill "$FX/vendor/gstack/digital-twin" digital-twin GSTACKTWIN
  run bash "$SCRIPT" --root "$FX" digital-twin
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "SKILL: $FX/vendor/gstack/digital-twin/SKILL.md" ]
  [ "${lines[1]}" = "also in: $V/media/digital-twin/SKILL.md (not loaded)" ]
  [[ "$output" == *"GSTACKTWIN"* ]] || false
}

@test "MengTo skills resolve by directory basename too" {
  vendor_fx
  skill "$V/ui/folder-name" other-name BYDIR
  run bash "$SCRIPT" --root "$FX" folder-name
  [[ "$output" == *"BYDIR"* ]] || false
}

@test "an unknown name lists every pack" {
  run bash "$SCRIPT" --root "$FX" nope
  [ "$output" = "no skill or pack named 'nope'. Packs: design marketing media content startup fundraising gstack web 3d games film illustration dev. Try --list." ]
}

@test "the real marketing index finishes under 10 seconds" {
  start="$(perl -MTime::HiRes=time -e 'print time')"
  bash "$SCRIPT" marketing > /dev/null
  end="$(perl -MTime::HiRes=time -e 'print time')"
  perl -e 'my $t = $ARGV[1] - $ARGV[0]; print "$t s\n"; exit($t < 10 ? 0 : 1)' "$start" "$end"
}

@test "the real web index fits one tool result (under 25000 characters)" {
  run bash "$SCRIPT" web
  [ "$status" -eq 0 ]
  [ "${lines[1]}" = "source: vendor" ]
  [ "${#output}" -lt 25000 ] || { echo "index is ${#output} chars"; return 1; }
  [[ "${lines[0]}" == "PACK web: "*" skills."* ]] || false
}

@test "--help prints the header comment and no code" {
  run bash "$SCRIPT" --help
  [ "$status" -eq 0 ]
  [ "${lines[${#lines[@]}-1]}" = "# Read-only: nothing is installed, linked, or written." ]
}

# git_log — a git on PATH that records each call, then runs the real one.
git_log() {
  GITLOG="$BATS_TEST_TMPDIR/git.log"; : > "$GITLOG"
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\necho "$*" >> "%s"\nexec "%s" "$@"\n' "$GITLOG" "$(command -v git)" \
    > "$BATS_TEST_TMPDIR/bin/git"
  chmod +x "$BATS_TEST_TMPDIR/bin/git"
}
checks_clone() { grep -c -- "$SS_MENGTO_DIR" "$GITLOG" || true; }

@test "the MengTo clone is checked only by calls that read it" {
  vendor_fx; clone_fx; git_log
  for target in design marketing media content startup gstack; do
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" run bash "$SCRIPT" --root "$FX" "$target"
    [ "$status" -eq 0 ]
    [ "$(checks_clone)" -eq 0 ] || { echo "$target:"; cat "$GITLOG"; return 1; }
  done
  for target in web --list glass; do
    : > "$GITLOG"
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" run bash "$SCRIPT" --root "$FX" "$target"
    [ "$status" -eq 0 ]
    [ "$(checks_clone)" -gt 0 ] || { echo "$target: no check"; return 1; }
  done
}

@test "an unreadable directory is reported and the rest of the pack still lists" {
  mkdir -p "$FX/design-skills/locked"; chmod 000 "$FX/design-skills/locked"
  run bash "$SCRIPT" --root "$FX" design
  chmod 755 "$FX/design-skills/locked"
  [ "$status" -eq 0 ]
  [[ "$output" == *"locked: Permission denied"* ]] || false
  [ "$(printf '%s\n' "$output" | grep '^typography')" = "typography"$'\t'"Type scale rules." ]
}

@test "an unreadable marketing directory is reported and the rest of the pack still lists" {
  mkdir -p "$FX/marketing-skills/seo/locked"; chmod 000 "$FX/marketing-skills/seo/locked"
  run bash "$SCRIPT" --root "$FX" marketing
  chmod 755 "$FX/marketing-skills/seo/locked"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
  [[ "$output" == *"locked: Permission denied"* ]] || false
  [[ "$output" == *"seo-audit"$'\t'"Audit a site for SEO."* ]] || false
}

@test "the loader skill handles unload" {
  grep -q 'unload <pack|skill>' "$REPO_ROOT/skills/superskills/SKILL.md"
  grep -q 'nothing is removed' "$REPO_ROOT/skills/superskills/SKILL.md"
}

# ── a directory name that holds a newline or TAB ─────────────────────────────
# Paths travel one per line and as "path<TAB>name", so such a name splits into
# two other paths. The first can be a sibling symlink that leads outside.

# split_trap <dir> <sep> — a skill in <dir>/x<sep>y, and <dir>/x a symlink to a
# file outside the tree.
split_trap() {
  mkdir -p "$1/x$2y"
  printf -- '---\nname: trapped\ndescription: d\n---\nTRAP\n' > "$1/x$2y/SKILL.md"
  echo OUTSIDE-TEXT > "$BATS_TEST_TMPDIR/outside.txt"
  ln -s "$BATS_TEST_TMPDIR/outside.txt" "$1/x"
}

# not_found <name> — the loader's whole output for a name it does not have.
not_found() {
  run bash "$SCRIPT" --root "$FX" "$1"
  [ "$status" -eq 1 ] || { echo "status $status: $output"; return 1; }
  [ "$output" = "no skill or pack named '$1'. Packs: design marketing media content startup fundraising gstack web 3d games film illustration dev. Try --list." ] \
    || { echo "$output"; return 1; }
}

@test "a newline in a directory name cannot lead the loader to a file outside the tree" {
  split_trap "$FX/design-skills" $'\n'
  not_found x
}

@test "a TAB in a directory name cannot lead the loader to a file outside the tree" {
  split_trap "$FX/design-skills" $'\t'
  not_found x
}

@test "a newline in a directory name cannot lead the loader to a file under the current directory" {
  mkdir -p "$FX/design-skills/x"$'\n'"docs" "$BATS_TEST_TMPDIR/cwd/docs"
  printf -- '---\nname: inner\n---\n' > "$FX/design-skills/x"$'\n'"docs/SKILL.md"
  printf -- '---\nname: victim\n---\nCWD-TEXT\n' > "$BATS_TEST_TMPDIR/cwd/docs/SKILL.md"
  cd "$BATS_TEST_TMPDIR/cwd"
  not_found victim
}

@test "the split-path trap is closed in the gstack source" {
  split_trap "$FX/vendor/gstack" $'\n'
  not_found x
}

@test "the split-path trap is closed in the MengTo source" {
  split_trap "$FX/vendor/mengto-skills/agent-skills/ui" $'\n'
  not_found x
}

@test "the split-path trap is closed in the marketing source" {
  split_trap "$FX/marketing-skills/seo" $'\n'
  not_found x
}

@test "a skipped path leaves its healthy siblings listed, counted and loadable" {
  split_trap "$FX/design-skills" $'\n'
  split_trap "$FX/marketing-skills/seo" $'\t'
  vendor_fx
  # The odd name may also be a parent of the skill's own directory.
  skill "$V/u"$'\n'"v/deep" deep DEEP
  run bash "$SCRIPT" --root "$FX" --list
  [ "$status" -eq 0 ]
  [ "$(row design)" = "design 2 skills source: repo" ]
  [ "$(row marketing)" = "marketing 1 skills source: repo" ]
  [ "$(row web)" = "web 1 skills source: vendor" ]
  run bash "$SCRIPT" --root "$FX" design
  [ "${lines[0]}" = "PACK design: 2 skills. Load one with /superskills <skill-name>." ]
  [ "${#lines[@]}" -eq 3 ]
  run bash "$SCRIPT" --root "$FX" typography
  [ "$status" -eq 0 ]
  [[ "$output" == *"BODY-typography"* ]] || false
}

@test "a root whose own path holds a space still lists and loads" {
  mv "$FX" "$BATS_TEST_TMPDIR/a repo"
  FX="$BATS_TEST_TMPDIR/a repo"
  run bash "$SCRIPT" --root "$FX" marketing
  [ "${lines[0]}" = "PACK marketing: 1 skills. Load one with /superskills <skill-name>." ]
  run bash "$SCRIPT" --root "$FX" typography
  [ "${lines[0]}" = "SKILL: $FX/design-skills/typography/SKILL.md" ]
}

@test "SKILL: prints a carriage return in a directory name as ?" {
  mkdir -p "$FX/design-skills/c"$'\r'"r"
  printf -- '---\nname: cr-skill\n---\n' > "$FX/design-skills/c"$'\r'"r/SKILL.md"
  run bash "$SCRIPT" --root "$FX" cr-skill
  [ "${lines[0]}" = "SKILL: $FX/design-skills/c?r/SKILL.md" ]
}
