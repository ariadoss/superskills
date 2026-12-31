#!/usr/bin/env bats
# skills/iac-scan/tools/drift.py: the opt-in live-versus-declared comparison.
# It must never print a value. Secrets are assembled at runtime.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TOOL="$REPO_ROOT/skills/iac-scan/tools/drift.py"
  D="$BATS_TEST_TMPDIR/declared.json"
  SECRET="hunter$(printf %s 2-very-private-value)"
  printf '{"resources":[{"name":"api","ports":[443],"settings":["LOG_LEVEL","DB_PASSWORD","JWT_SECRET","API_TOKEN"]}]}' > "$D"
}

drift() { printf '%s' "$1" | python3 "$TOOL" --declared "$D" --live - 2>&1; }
live() { printf '{"resources":[{"name":"api",%s}]}' "$1"; }

@test "matching live state is clean and exits 0" {
  run drift "$(live '"ports":[443],"settings":{"LOG_LEVEL":"info","DB_PASSWORD":{"ref":"kv/db"},"JWT_SECRET":"@Microsoft.KeyVault(SecretUri=x)","API_TOKEN":"${API_TOKEN}"}')"
  [ "$status" -eq 0 ] || { echo "$output"; false; }
}

@test "an open port that is not declared" {
  run drift "$(live '"ports":[443,{"port":8080,"source":"0.0.0.0/0"}]')"
  [ "$status" -eq 1 ] || { echo "$output"; false; }
  [[ "$output" == *"UNDECLARED-PORT"*"api"*"8080"* ]] || false
}

@test "a sensitive port open to the world is HIGH, including inside a range" {
  run drift "$(live '"ports":[{"port":"3000-4000","source":"*"}]')"
  [[ "$output" == *"HIGH"*"PUBLIC-SENSITIVE-PORT"* ]] || { echo "$output"; false; }
}

@test "a setting present live but not declared, and a declared one missing" {
  run drift "$(live '"settings":{"LOG_LEVEL":"info","DEBUG":"1"}')"
  [[ "$output" == *"UNDECLARED-SETTING"*"DEBUG"* ]] || { echo "$output"; false; }
  [[ "$output" == *"MISSING-SETTING"*"DB_PASSWORD"* ]] || false
}

@test "a literal secret where a reference is expected, value never printed" {
  run drift "$(live "\"settings\":{\"DB_PASSWORD\":\"$SECRET\"}")"
  [ "$status" -eq 1 ] || false
  [[ "$output" == *"LITERAL-SECRET"*"DB_PASSWORD"* ]] || { echo "$output"; false; }
  [[ "$output" != *"$SECRET"* ]] || false
  [[ "$output" != *"very-private"* ]] || false
}

@test "credentials inside a URL are a literal secret whatever the name" {
  # built in a variable: bash 3.2 brace-expands {a,b} inside "$(...)"
  json="\"settings\":[{\"name\":\"DATABASE_URL\",\"value\":\"postgres://u:$SECRET@h/db\"}]"
  run drift "$(live "$json")"
  [[ "$output" == *"LITERAL-SECRET"*"DATABASE_URL"* ]] || { echo "$output"; false; }
  [[ "$output" != *"very-private"* ]] || false
}

@test "public keys, key ids and ordinary settings are not called secrets" {
  run drift "$(live '"settings":{"STRIPE_PUBLISHABLE_KEY":"pk_live_x","ACCESS_KEY_ID":"x","TOKEN_URL":"https://x/token","LOG_LEVEL":"information"}')"
  [[ "$output" != *"LITERAL-SECRET"* ]] || { echo "$output"; false; }
}

@test "one secret reused across purposes is found by hash and not printed" {
  json="\"settings\":{\"JWT_SECRET\":\"$SECRET\",\"API_TOKEN\":\"$SECRET\"}"
  run drift "$(live "$json")"
  [[ "$output" == *"REUSED-SECRET"*"api/API_TOKEN"*"api/JWT_SECRET"* ]] || { echo "$output"; false; }
  [[ "$output" != *"very-private"* ]] || false
}

@test "one secret reference under two names is reuse; the same name on two services is not" {
  run drift "$(live '"settings":{"JWT_SECRET":{"ref":"kv/one"},"API_TOKEN":{"ref":"kv/one"}}')"
  [[ "$output" == *"REUSED-SECRET"* ]] || { echo "$output"; false; }
  run drift "{\"resources\":[{\"name\":\"api\",\"settings\":{\"DB_PASSWORD\":\"$SECRET\"}},{\"name\":\"worker\",\"settings\":{\"DB_PASSWORD\":\"$SECRET\"}}]}"
  [[ "$output" != *"REUSED-SECRET"* ]] || { echo "$output"; false; }
}

@test "the same secret in two environments is reuse" {
  run drift "{\"resources\":[{\"name\":\"api\",\"env\":\"prod\",\"settings\":{\"DB_PASSWORD\":\"$SECRET\"}},{\"name\":\"api-stg\",\"env\":\"staging\",\"settings\":{\"DB_PASSWORD\":\"$SECRET\"}}]}"
  [[ "$output" == *"REUSED-SECRET"* ]] || { echo "$output"; false; }
}

@test "KEY=VALUE strings (docker inspect) are read by name" {
  run drift "$(live "\"settings\":[\"DB_PASSWORD=$SECRET\"]")"
  [[ "$output" == *"LITERAL-SECRET"*"DB_PASSWORD"* ]] || { echo "$output"; false; }
  [[ "$output" != *"very-private"* ]] || false
}

@test "bad or empty live input is an error, never clean, and echoes nothing" {
  run drift "not json $SECRET"
  [ "$status" -eq 2 ] || false
  [[ "$output" != *"very-private"* ]] || false
  run drift ""
  [ "$status" -eq 2 ] || false
  run drift '{"resources":[]}'
  [ "$status" -eq 2 ] || false
  run drift "$(live "\"settings\":[\"$SECRET\"]")"
  [ "$status" -eq 2 ] || false
  [[ "$output" != *"very-private"* ]] || false
  run drift "$(live "\"ports\":[\"$SECRET\"]")"
  [ "$status" -eq 2 ] || false
  [[ "$output" != *"very-private"* ]] || false
}

@test "a secret that lands in a name is redacted" {
  key="AKIA$(printf %s QYLPMST7 ZXCVBNMA)"
  run drift "$(live "\"settings\":{\"$key\":\"x\"}")"
  [[ "$output" != *"QYLPMST7"* ]] || { echo "$output"; false; }
}

@test "the skill makes drift opt-in and read-only" {
  f="$REPO_ROOT/skills/iac-scan/SKILL.md"
  grep -q 'tools/drift.py' "$f"
  grep -qi 'opt-in' "$f"
  grep -q 'never part of the auto-run' "$f"
}

@test "a live resource with nothing to compare is an error, not clean" {
  run drift '{"resources":[{"name":"api","settings":null}]}'
  [ "$status" -eq 2 ] || { echo "$output"; false; }
}

@test "a live setting in an unknown shape is an error, not silently skipped" {
  json='"settings":{"DB_PASSWORD":{"plain":"abc12345678"}}'
  run drift "$(live "$json")"
  [ "$status" -eq 2 ] || { echo "$output"; false; }
}

@test "input shapes that would read as clean are refused" {
  printf '{"resources":[{"name":"api","ports":[22,2]}]}' > "$D"
  for bad in '"ports":[{"port":22,"source":["0.0.0.0/0"]}]' \
             '"ports":"22"' \
             '"ports":{"2":1}' \
             '"ports":[{"port":"30-20"}]'; do
    run drift "$(live "$bad")"
    [ "$status" -eq 2 ] || { echo "$bad -> $status $output"; false; }
  done
}

@test "a null port source means open to the world" {
  printf '{"resources":[{"name":"api","ports":[22]}]}' > "$D"
  run drift "$(live '"ports":[{"port":22,"source":null}]')"
  [[ "$output" == *"PUBLIC-SENSITIVE-PORT"* ]] || { echo "$output"; false; }
}

@test "PASS and PASSPHRASE settings are secrets" {
  local json  # not inline: bash 3.2 brace-expands commas inside "$(f "{..}")"
  json="$(printf '{"resources":[{"name":"api","settings":{"DB_PASS":"%s","SSH_PASSPHRASE":"%s","BYPASS_CACHE":"sometimes"}}]}' "$SECRET" "$SECRET")"
  run drift "$json"
  [[ "$output" == *"LITERAL-SECRET"*"DB_PASS "* ]] || { echo "$output"; false; }
  [[ "$output" == *"LITERAL-SECRET"*"SSH_PASSPHRASE"* ]] || false
  [[ "$output" != *"BYPASS_CACHE holds"* ]] || false
  [[ "$output" != *"$SECRET"* ]] || false
}

@test "the documented pipeline silences jq, whose errors quote live values" {
  grep -qF "}]}' 2>/dev/null \\" "$REPO_ROOT/skills/iac-scan/SKILL.md"
}
