#!/usr/bin/env bats
# Table-driven: each row is a fixture command string. Nothing is executed.
# asks/silent run inside `||` contexts, where bash ignores errexit, so every
# non-final assertion in them ends in `|| return 1`.

GUARD="$BATS_TEST_DIRNAME/../scripts/destructive-guard.sh"

run_guard() {  # $1 = command string, $2 = tool name (default Bash)
  local payload; ulimit -t 20
  payload="$(jq -n --arg c "$1" --arg t "${2:-Bash}" '{tool_name:$t, tool_input:{command:$c}}')"
  run bash -c 'printf "%s" "$1" | "$2"' _ "$payload" "$GUARD"
}

asks() {  # $1 = command, $2 = expected reason fragment
  run_guard "$1"
  [ "$status" -eq 0 ] || return 1
  [ "$(printf '%s' "$output" | jq -r '.hookSpecificOutput.permissionDecision')" = "ask" ] || return 1
  [ "$(printf '%s' "$output" | jq -r '.hookSpecificOutput.hookEventName')" = "PreToolUse" ] || return 1
  [[ "$(printf '%s' "$output" | jq -r '.hookSpecificOutput.permissionDecisionReason')" == *"$2"* ]]
}

silent() {
  run_guard "$1" "${2:-Bash}"
  [ "$status" -eq 0 ] || return 1
  [ -z "$output" ]
}

@test "asks on destructive commands" {
  local rows=(
    'rm -rf /|rm -rf'
    'rm -rf ~/Sites|rm -rf'
    'rm -fr ../other|rm -rf'
    'rm -r -f src|rm -rf'
    'rm --recursive --force docs|rm -rf'
    'sudo rm -rf /var/lib/x|rm -rf'
    'rm -rf node_modules /etc|rm -rf'
    'rm -rf /tmp/../etc|rm -rf'
    'git push --force|force push'
    'git push -f origin main|force push'
    'git push origin main --force|force push'
    'git -C repo push -f|force push'
    'git reset --hard HEAD~3|git reset --hard'
    'git clean -fd|git clean'
    'git clean -fdx|git clean'
    'git checkout -- .|git checkout -- .'
    'psql -c "DROP TABLE users"|DROP'
    'mysql -e "drop database prod"|DROP'
    'psql mydb <<EOF
DROP TABLE users;
EOF|DROP'
    'psql -c "drop schema app cascade"|DROP'
    'kubectl delete pod web-1|kubectl delete'
    'docker system prune -af|docker system prune'
    'echo done && git reset --hard|git reset --hard'
    'ls; rm -rf /home/x|rm -rf'
    'git clean -d -f|git clean'
    'git clean --force -d|git clean'
    'git push origin +feature|force push'
    'git push origin HEAD:+x|force push'
    'git push origin main:+main|force push'
    '\\rm -rf ~|rm -rf'
    'git push --force-with-lease -f|force push'
    'git push --force-with-lease --force origin feat|force push'
    '/bin/rm -rf x|rm -rf'
    'echo `git reset --hard`|git reset --hard'
    'echo hi `git reset --hard`|git reset --hard'
    'echo "`git reset --hard`"|git reset --hard'
    'echo `kubectl delete pod x`|kubectl delete'
    'echo `docker system prune -f`|docker system prune'
    'echo "a\"b" ; git reset --hard|git reset --hard'
    'echo a\;b; git reset --hard|git reset --hard'
    'echo hi `rm -rf /home/x`|rm -rf'
    '(rm -rf x)|rm -rf'
    'echo "$(rm -rf /home/x)"|rm -rf'
  )
  local row
  for row in "${rows[@]}"; do
    asks "${row%%|*}" "${row##*|}" || { echo "should ask: ${row%%|*}" >&2; return 1; }
  done
}

@test "asks on DROP TABLE piped into a SQL client" {
  asks 'echo "DROP TABLE users" | psql mydb' DROP
}

@test "stays silent on near-misses and safe commands" {
  local rows=(
    'git push --force-with-lease'
    'git push --force-with-lease origin main'
    'git push origin main'
    'git push -u origin feature'
    'git reset --soft HEAD~1'
    'git reset HEAD file'
    'git clean -n'
    'git clean -d -n'
    'echo `git status`'
    'echo `kubectl get pods`'
    'echo "a\"b git reset --hard"'
    'echo a\;git reset --hard'
    'git clean --dry-run -d'
    'git push origin feat:other'
    'git push --force-with-lease=feat origin feat'
    'git checkout -- file.txt'
    'git checkout main'
    'rm -rf node_modules'
    'rm -rf dist build coverage'
    'rm -rf ./target .next'
    'rm -rf /tmp/scratch-123'
    'rm -rf /private/tmp/x'
    'rm file.txt'
    'rm -r olddir'
    'ls -la'
    'kubectl get pods'
    'docker ps'
    'docker system df'
    'select * from tables'
    'echo "git push --force"'
    'echo "rm -rf /"'
    "printf 'DROP TABLE users'"
    'git commit -m "never git reset --hard here"'
    'grep -r "kubectl delete" docs'
    'echo "DROP TABLE users"'
    'grep DROP schema.sql'
    'sudo grep "DROP TABLE" schema.sql'
    'psql mydb < dump.sql'
  )
  local row
  for row in "${rows[@]}"; do
    silent "$row" || { echo "should be silent: $row" >&2; return 1; }
  done
}

@test "ignores non-Bash tools, empty and malformed input" {
  silent 'rm -rf /' Edit
  run bash -c 'printf "" | "$1"' _ "$GUARD"
  [ "$status" -eq 0 ]; [ -z "$output" ]
  run bash -c 'printf "not json" | "$1"' _ "$GUARD"
  [ "$status" -eq 0 ]; [ -z "$output" ]
}

@test "never executes the inspected command" {
  local marker="$BATS_TEST_TMPDIR/ran"
  run_guard "touch $marker; rm -rf /; \$(touch $marker)"
  [ "$status" -eq 0 ]
  [ ! -e "$marker" ]
}

@test "patterns come from the shared lib" {
  grep -q 'destructive-patterns.sh' "$GUARD"
  [ -f "$BATS_TEST_DIRNAME/../scripts/lib/destructive-patterns.sh" ]
}

# Wall-clock bounds are generous (about 2x the usual time) so a parallel suite does not flake them.
@test "a 20KB command finishes fast and still decides correctly" {
  local filler; filler="$(printf 'word %.0s' $(seq 1 4000))"
  local start=$SECONDS
  run_guard "git commit -m \"$filler git reset --hard\""
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run_guard "$filler; git reset --hard"
  [ "$status" -eq 0 ]
  [[ "$output" == *'"ask"'* ]] || false
  [ $((SECONDS - start)) -le 4 ]
}

@test "a 100KB command finishes within a few seconds and decides correctly" {
  local filler; filler="$(printf 'word %.0s' $(seq 1 20000))"
  local start=$SECONDS
  run_guard "git commit -m \"$filler git reset --hard\""
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  run_guard "$filler; git reset --hard"
  [ "$status" -eq 0 ]
  [[ "$output" == *'"ask"'* ]] || false
  [ $((SECONDS - start)) -le 12 ]
}
