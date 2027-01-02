#!/usr/bin/env bats
# /autopilot chains skills by name and breaks silently when a name drifts, so the
# wiring is pinned here.
setup() {
  R="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
}

@test "autopilot ships in the coding pack" {
  export SS_PACKS=coding
  source "$R/scripts/lib/skills-lib.sh"
  [[ " $PACK_CODING_REPO " == *" autopilot "* ]] || false
}

@test "every superskills stage autopilot invokes exists in this repo" {
  for s in deep-interview write-plan subagent-driven-development qa-full finish-branch worktrees; do
    grep -q "/$s" "$R/skills/autopilot/SKILL.md" || { echo "autopilot does not name /$s"; return 1; }
    [ -f "$R/skills/$s/SKILL.md" ] || { echo "missing skill $s"; return 1; }
  done
}

@test "hostile-qa ships in the coding pack as a run-by-hand skill" {
  source "$R/scripts/lib/skills-lib.sh"
  [[ " $PACK_CODING_REPO " == *" hostile-qa "* ]] || false
  grep -q '^disable-model-invocation: true$' "$R/skills/hostile-qa/SKILL.md"
}

@test "autopilot records its upstream" {
  grep -q 'upstream: https://github.com/Yeachan-Heo/oh-my-claudecode' "$R/skills/autopilot/SKILL.md"
}

@test "Skill calls are required for Claude Code, while other hosts read and run the skill" {
  grep -qF 'In Claude Code, invoke each stage' "$R/skills/autopilot/SKILL.md"
  grep -qF 'In Codex or another host without that tool,' "$R/skills/autopilot/SKILL.md"
  grep -qF 'A read' "$R/skills/autopilot/SKILL.md"
}
