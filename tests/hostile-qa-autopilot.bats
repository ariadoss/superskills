#!/usr/bin/env bats
# /hostile-qa is a /qa-full check, and /autopilot chains skills by name. Both break
# silently when a name drifts, so the wiring is pinned here.
setup() {
  R="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
}

@test "hostile-qa and autopilot ship in the coding pack" {
  export SS_PACKS=coding
  source "$R/scripts/lib/skills-lib.sh"
  [[ " $PACK_CODING_REPO " == *" hostile-qa "* ]] || false
  [[ " $PACK_CODING_REPO " == *" autopilot "* ]] || false
}

@test "calling /hostile-qa inside /qa-full delivers its step file" {
  source "$R/scripts/lib/qa-full-step-lib.sh"
  [ "$(qfs_step_for_skill hostile-qa)" = "08b-hostile-qa.md" ]
  qfs_all_skills | tr ' ' '\n' | grep -qx hostile-qa
}

@test "the qa-full report template has a /hostile-qa ledger row and a blocker line" {
  f="$R/skills/qa-full/steps/10-final-verdict-report.md"
  grep -qE '^\| /hostile-qa \(Step 8b\)' "$f"
  grep -qE '^- `/hostile-qa` HIGH' "$f"
  grep -q '/hostile-qa' "$R/ENGINEERING_STANDARDS.md"
}

@test "a hostile-qa ledger row needs the Skill call behind it" {
  source "$R/scripts/lib/qa-full-ledger-lib.sh"
  printf '| /hostile-qa (Step 8b) | FIXED(1) | matrix |\n' > "$BATS_TEST_TMPDIR/r.md"
  : > "$BATS_TEST_TMPDIR/t.jsonl"
  run qfl_missing "$BATS_TEST_TMPDIR/r.md" "$BATS_TEST_TMPDIR/t.jsonl"
  [[ "$output" == *hostile-qa* ]] || false
  printf '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"Skill","input":{"skill":"hostile-qa"}}]}}\n' > "$BATS_TEST_TMPDIR/t.jsonl"
  run qfl_missing "$BATS_TEST_TMPDIR/r.md" "$BATS_TEST_TMPDIR/t.jsonl"
  [ -z "$output" ]
}

@test "every superskills stage autopilot invokes exists in this repo" {
  for s in deep-interview write-plan subagent-driven-development qa-full finish-branch worktrees; do
    grep -q "/$s" "$R/skills/autopilot/SKILL.md" || { echo "autopilot does not name /$s"; return 1; }
    [ -f "$R/skills/$s/SKILL.md" ] || { echo "missing skill $s"; return 1; }
  done
}

@test "both adapted skills record their upstream" {
  for s in hostile-qa autopilot; do
    grep -q 'upstream: https://github.com/Yeachan-Heo/oh-my-claudecode' "$R/skills/$s/SKILL.md"
  done
}
