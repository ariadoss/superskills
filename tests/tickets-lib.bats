#!/usr/bin/env bats
# Unit tests for skills/tickets/scripts/tickets-lib.sh. Hermetic: every test
# gets its own TICKETS_DIR under BATS_TEST_TMPDIR and a fixed clock.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  export TICKETS_DIR="$BATS_TEST_TMPDIR/board"
  export TK_NOW_EPOCH=1765035012   # 2025-12-06T15:30:12Z
  # shellcheck source=../skills/tickets/scripts/tickets-lib.sh
  source "$REPO_ROOT/skills/tickets/scripts/tickets-lib.sh"
}

write_fixture() { # <id> <state> <extra front-matter lines...>
  local id="$1" state="$2"; shift 2
  mkdir -p "$TICKETS_DIR"
  {
    printf -- '---\nid: %s\ntitle: fixture %s\nstate: %s\npriority: P2\n' "$id" "$id" "$state"
    printf 'created: 2025-12-06T15:30:12Z\nfiled_by: planner\nparent:\n'
    for l in "$@"; do printf '%s\n' "$l"; done
    printf -- '---\n\n## Goal\ng\n\n## Done when\n- [ ] `true` exits 0\n\n## Out of scope\nnothing\n\n## Log\n- created\n'
  } > "$TICKETS_DIR/$id.md"
}

@test "tk_dir honours TICKETS_DIR and makes the board self-ignoring" {
  run tk_dir
  [ "$status" -eq 0 ] || false
  [ "$output" = "$TICKETS_DIR" ] || { echo "got: $output"; return 1; }
  [ "$(cat "$TICKETS_DIR/.gitignore")" = "*" ] || false
  [ -d "$TICKETS_DIR/.locks" ] || false
}

@test "tk_get reads a front-matter key and stops at the closing fence" {
  write_fixture T1 triage "touches: a b"
  [ "$(tk_get "$TICKETS_DIR/T1.md" touches)" = "a b" ] || false
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = "triage" ] || false
  [ -z "$(tk_get "$TICKETS_DIR/T1.md" Goal)" ] || false
}

@test "tk_set rewrites one key and leaves the body untouched" {
  write_fixture T1 triage "touches: a"
  local before_body; before_body="$(sed -n '/^## Goal/,$p' "$TICKETS_DIR/T1.md")"
  tk_set "$TICKETS_DIR/T1.md" state agent-working
  [ "$(tk_get "$TICKETS_DIR/T1.md" state)" = "agent-working" ] || false
  [ "$(sed -n '/^## Goal/,$p' "$TICKETS_DIR/T1.md")" = "$before_body" ] || false
}

@test "tk_set fills an empty key" {
  write_fixture T1 triage "touches: a" "criteria_sha:"
  tk_set "$TICKETS_DIR/T1.md" criteria_sha abc123
  [ "$(tk_get "$TICKETS_DIR/T1.md" criteria_sha)" = "abc123" ] || false
}

@test "tk_section prints only the lines under one heading" {
  write_fixture T1 triage "touches: a"
  run tk_section "$TICKETS_DIR/T1.md" "Done when"
  [ "$output" = '- [ ] `true` exits 0' ] || { echo "got: $output"; return 1; }
}
