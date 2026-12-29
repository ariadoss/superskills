#!/usr/bin/env bats
# /team: the lane script must never lose a lane's work, and the skill's wiring
# (pack, autopilot, the sibling scripts it borrows) breaks silently when it drifts.
setup() {
  R="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  L="$R/scripts/team-lane"
  cd "$BATS_TEST_TMPDIR" || return 1
  git init -q -b feat repo && cd repo || return 1
  git config user.email t@example.invalid && git config user.name t
  echo base > a.txt && git add a.txt && git commit -qm base
}

commit_in() { echo "$3" > "$1/$2" && git -C "$1" add "$2" && git -C "$1" commit -qm "$2"; }

@test "add makes an ignored worktree on its own branch from HEAD, and is repeatable" {
  run bash "$L" add p-t1
  [ "$status" -eq 0 ]
  dir="$output"
  [ -f "$dir/a.txt" ]
  [ "$(git -C "$dir" branch --show-current)" = "team/p-t1" ]
  [ -z "$(git status --porcelain)" ]
  run bash "$L" add p-t1
  [ "$status" -eq 0 ]
  [ "$output" = "$dir" ]
}

@test "add refuses uncommitted tracked changes and a bad name" {
  run bash "$L" add ../x
  [ "$status" -eq 2 ]
  echo changed > a.txt
  run bash "$L" add p-t1
  [ "$status" -eq 1 ]
  [[ "$output" == *"uncommitted"* ]] || false
}

@test "merge brings both lanes in with merge commits, then drop removes them" {
  one=$(bash "$L" add p-t1) && two=$(bash "$L" add p-t2)
  commit_in "$one" one.txt 1 && commit_in "$two" two.txt 2
  bash "$L" merge p-t1 && bash "$L" merge p-t2
  [ -f one.txt ] && [ -f two.txt ] || false
  [ "$(git log --merges --oneline | wc -l | tr -d ' ')" = 2 ]
  bash "$L" drop p-t1 && bash "$L" drop p-t2
  [ ! -e "$one" ] && [ ! -e "$two" ] || false
  [ -z "$(git branch --list 'team/*')" ]
}

@test "merge refuses a lane with work nobody committed" {
  one=$(bash "$L" add p-t1)
  commit_in "$one" one.txt 1
  echo stray > "$one/stray.txt"
  run bash "$L" merge p-t1
  [ "$status" -eq 1 ]
  [[ "$output" == *stray.txt* ]] || false
  [ ! -f one.txt ]
}

@test "a conflict is left in the tree to resolve and reported" {
  one=$(bash "$L" add p-t1) && two=$(bash "$L" add p-t2)
  commit_in "$one" a.txt one && commit_in "$two" a.txt two
  bash "$L" merge p-t1
  run bash "$L" merge p-t2
  [ "$status" -eq 1 ]
  [[ "$output" == *"a.txt"* ]] || false
  git rev-parse -q --verify MERGE_HEAD
}

@test "a lead that is itself a linked worktree can run a lane" {
  git worktree add -q "$BATS_TEST_TMPDIR/lead" -b lead && cd "$BATS_TEST_TMPDIR/lead" || return 1
  one=$(bash "$L" add p-t1)
  [[ "$one" == */lead/.worktrees/team-p-t1 ]] || false
  [ -z "$(git status --porcelain)" ]
  commit_in "$one" one.txt 1
  bash "$L" merge p-t1
  [ -f one.txt ]
  bash "$L" drop p-t1
  [ ! -e "$one" ]
}

@test "drop never removes unmerged or uncommitted work" {
  one=$(bash "$L" add p-t1)
  commit_in "$one" one.txt 1
  run bash "$L" drop p-t1
  [ "$status" -eq 1 ]
  [ -f "$one/one.txt" ]
  bash "$L" merge p-t1
  echo stray > "$one/stray.txt"
  run bash "$L" drop p-t1
  [ "$status" -eq 1 ]
  [ -f "$one/stray.txt" ]
}

@test "team ships in the coding pack and autopilot builds with it" {
  export SS_PACKS=coding
  source "$R/scripts/lib/skills-lib.sh"
  [[ " $PACK_CODING_REPO " == *" team "* ]] || false
  grep -q '`/team`' "$R/skills/autopilot/SKILL.md"
}

@test "the skill finds its scripts through an installed symlink" {
  home="$BATS_TEST_TMPDIR/skills/team" && mkdir -p "$home"
  ln -s "$R/skills/team/SKILL.md" "$home/SKILL.md"
  snippet=$(awk '/^```bash$/{f=1;next} /^```$/{if(f)exit} f' "$R/skills/team/SKILL.md" \
    | sed "s|<this skill's base directory>|$home|")
  run bash -c "$snippet"
  [ "$output" = "$R" ]
  for f in scripts/validate-plan-graph scripts/team-lane \
    skills/subagent-driven-development/scripts/{task-brief,review-package,sdd-workspace} \
    skills/subagent-driven-development/{implementer-prompt,task-reviewer-prompt,code-reviewer}.md; do
    [ -f "$R/$f" ] || { echo "missing $f"; return 1; }
  done
}
