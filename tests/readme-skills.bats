#!/usr/bin/env bats
# The README's "## Skills (N)" header, its command table, and skills/ drifted
# apart twice (41 in the header while two skills had no row, then 44 with 42
# rows). All three are checked together so the next skill added without a
# README row fails here instead of shipping a wrong count.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  README="$REPO_ROOT/README.md"
  section="$(awk '/^## Skills \(/{f=1} f&&/^## /&&!/^## Skills \(/{exit} f' "$README")"
}

@test "the Skills header count equals the number of skills/ directories" {
  header="$(printf '%s\n' "$section" | head -1 | sed -E 's/^## Skills \(([0-9]+)\).*/\1/')"
  dirs="$(find "$REPO_ROOT/skills" -mindepth 2 -maxdepth 2 -name SKILL.md | wc -l | tr -d ' ')"
  [ "$header" = "$dirs" ] || { echo "header says $header, skills/ has $dirs"; return 1; }
}

@test "every skills/ directory has a row in the Skills table" {
  missing=""
  for d in "$REPO_ROOT"/skills/*/; do
    n="$(basename "$d")"
    [ -f "$d/SKILL.md" ] || continue
    printf '%s\n' "$section" | grep -q "^| \`/$n\`" || missing="$missing $n"
  done
  [ -z "$missing" ] || { echo "no README row for:$missing"; return 1; }
}

@test "the intro counts match the five skill trees" {
  line="$(grep -m1 ' in-repo skills + ' "$README")"
  counts="$(printf '%s\n' "$line" | sed -nE 's/^([0-9]+) in-repo skills \+ ([0-9]+) fundraising skills \+ ([0-9]+) gstack skills \+ ([0-9]+) marketing skills \+ ([0-9]+) design skills.*/\1 \2 \3 \4 \5/p')"
  [ -n "$counts" ] || { echo "intro count line not found"; return 1; }
  read -r inrepo fundraising gstack marketing design <<< "$counts"
  [ "$inrepo" = "$(find "$REPO_ROOT/skills" -mindepth 2 -maxdepth 2 -name SKILL.md | wc -l | tr -d ' ')" ] || false
  [ "$fundraising" = "$(find "$REPO_ROOT/fundraising-skills" -mindepth 2 -maxdepth 2 -name SKILL.md | wc -l | tr -d ' ')" ] || false
  [ "$gstack" = "$(ls -d "$REPO_ROOT"/vendor/gstack/*/SKILL.md | wc -l | tr -d ' ')" ] || false
  [ "$marketing" = "$(find "$REPO_ROOT/marketing-skills" -name SKILL.md | wc -l | tr -d ' ')" ] || false
  [ "$design" = "$(find "$REPO_ROOT/design-skills" -name SKILL.md | wc -l | tr -d ' ')" ] || false
}

@test "the coding pack prose count matches PACK_CODING_REPO and PACK_CODING_GSTACK" {
  source "$REPO_ROOT/scripts/lib/skills-lib.sh"
  repo_n="$(wc -w <<< "$PACK_CODING_REPO" | tr -d ' ')"
  gstack_n="$(wc -w <<< "$PACK_CODING_GSTACK" | tr -d ' ')"
  total=$((repo_n + gstack_n))
  line="$(grep -m1 -E '\([0-9]+ skills: [0-9]+ in-repo \+ [0-9]+ via gstack' "$README")"
  [[ "$line" == *"($total skills: $repo_n in-repo + $gstack_n via gstack"* ]] || { echo "coding pack line drift: $line (expected $total/$repo_n/$gstack_n)"; return 1; }
}

@test "the marketing credits line matches the marketing tree count" {
  line="$(grep -m1 '^- \[kostja94/marketing-skills\]' "$README")"
  # local-tts was written here, so it is not one of the credited skills.
  count="$(find "$REPO_ROOT/marketing-skills" -name SKILL.md ! -path '*/skills/local-tts/*' | wc -l | tr -d ' ')"
  [[ "$line" == *": $count marketing skills"* ]] || { echo "credits line drift: $line (expected $count)"; return 1; }
}
