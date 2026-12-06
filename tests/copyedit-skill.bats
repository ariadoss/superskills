#!/usr/bin/env bats
# /copyedit SKILL.md: frontmatter, required workflow content, and that every
# path it names exists.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  SKILL="$REPO_ROOT/skills/copyedit/SKILL.md"
}

@test "SKILL.md exists with name equal to its directory" {
  [ -f "$SKILL" ]
  run sed -n '2p' "$SKILL"
  [ "$output" = "name: copyedit" ]
}

@test "frontmatter is delimited and carries a non-empty description" {
  [ "$(sed -n '1p' "$SKILL")" = "---" ]
  close="$(awk 'NR>1 && /^---$/{print NR; exit}' "$SKILL")"
  [ -n "$close" ]
  fm="$(sed -n "2,$((close-1))p" "$SKILL")"
  printf '%s\n' "$fm" | grep -q '^description:'
  desc="$(printf '%s\n' "$fm" | awk '/^description:/{f=1;next} f&&/^[a-z-]+:/{exit} f')"
  [ "$(printf '%s' "$desc" | wc -w | tr -d ' ')" -ge 20 ]
}

@test "description names the triggers and hands judgment work elsewhere" {
  run grep -c -E 'doubled words|a/an|could of' "$SKILL"
  [ "$output" -ge 1 ]
  grep -q 'Do not use' "$SKILL"
}

@test "the CLI path named in SKILL.md exists" {
  grep -q 'toolkit/copyedit.py' "$SKILL"
  [ -f "$REPO_ROOT/skills/copyedit/toolkit/copyedit.py" ]
}

@test "the review step is confirm-or-revert on ledger rows" {
  grep -q 'CONFIRM' "$SKILL"
  grep -q 'REVERT' "$SKILL"
  grep -q 'never rewrite' "$SKILL"
}

@test "the three-round limit is stated" {
  grep -q 'three review rounds' "$SKILL"
  grep -q 'after round three' "$SKILL"
}

@test "the source file is never overwritten" {
  grep -q 'never overwrite the source' "$SKILL"
}

@test "the mask limits and the wrapped-dash warning are documented" {
  grep -q 'single-quoted' "$SKILL"
  grep -q 'wraps at a dash' "$SKILL"
}

@test "ENGINEERING_STANDARDS.md is referenced and exists" {
  grep -q 'ENGINEERING_STANDARDS.md' "$SKILL"
  [ -f "$REPO_ROOT/ENGINEERING_STANDARDS.md" ]
}

@test "the skill lints clean" {
  run bash "$REPO_ROOT/scripts/lint-skills.sh" "$REPO_ROOT"
  [ "$status" -eq 0 ]
}

@test "merged rows are documented as all-or-nothing" {
  grep -q 'merged row' "$SKILL"
  grep -q 'cannot be partly accepted' "$SKILL"
  grep -q 'restores the whole line' "$SKILL"
}

@test "a review round is defined and the ledger cell encoding is described" {
  grep -q 'A round is one full pass over the' "$SKILL"
  grep -q 'revert every row still undecided' "$SKILL"
  grep -q 'JSON strings' "$SKILL"
}

@test "the flag rule ids named in SKILL.md are exactly the ids in FLAG_RULES" {
  named="$(grep 'Rule ids:' "$SKILL" | grep -o '`[a-z-]*`' | tr -d '`' | sort | paste -sd' ' -)"
  actual="$(cd "$REPO_ROOT/skills/copyedit/toolkit" && python3 -B -I -c "
import sys; sys.path.insert(0, '.')
import flags
print(' '.join(sorted(r for r, _ in flags.FLAG_RULES)))")"
  [ -n "$actual" ]
  [ "$named" = "$actual" ] || { echo "SKILL.md: $named"; echo "FLAG_RULES: $actual"; return 1; }
}

@test "--flags and --report are documented, with the thresholds file and the never-edit rule" {
  grep -q -- '--flags' "$SKILL"
  grep -q -- '--report' "$SKILL"
  grep -q 'toolkit/data/thresholds.json' "$SKILL"
  grep -q 'Never edit text because of a flag unless the author asks' "$SKILL"
  [ -f "$REPO_ROOT/skills/copyedit/toolkit/data/thresholds.json" ]
}
