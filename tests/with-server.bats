#!/usr/bin/env bats
# Tests for scripts/lib/with-server.sh. Each test uses an ephemeral port and a
# tiny python3 stdlib server; teardown kills anything left in a test's group.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  # shellcheck source=/dev/null
  source "$REPO_ROOT/scripts/lib/with-server.sh"
  LOG="$BATS_TEST_TMPDIR/server.log"
  PORT="$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')"
  SRV="$BATS_TEST_TMPDIR/srv.py"
  cat > "$SRV" <<'PY'
import socket, sys, time
port = int(sys.argv[1]); noise = int(sys.argv[2]) if len(sys.argv) > 2 else 0
s = socket.socket(); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("127.0.0.1", port)); s.listen(8)
sys.stdout.write("x" * noise); sys.stdout.flush()
sys.stderr.write("y" * noise); sys.stderr.flush()
while True:
    c, _ = s.accept(); c.close()
PY
  PIDFILE="$BATS_TEST_TMPDIR/pids"
}

teardown() {
  pkill -f "$SRV" 2>/dev/null || true
}

# bats exempts "! cmd" from errexit, so negate explicitly.
not() { if "$@" >/dev/null 2>&1; then return 1; fi; }

listening() { (exec 3<>"/dev/tcp/127.0.0.1/$PORT") 2>/dev/null; }

@test "runs the command while the server is up and stops it afterwards" {
  run with_server -p "$PORT" -l "$LOG" -s "python3 $SRV $PORT" -- \
    bash -c "exec 3<>/dev/tcp/127.0.0.1/$PORT && echo reached"
  [ "$status" -eq 0 ]
  [[ "$output" == *reached* ]] || false
  not listening
}

@test "propagates the command's exit status and still stops the server" {
  run with_server -p "$PORT" -l "$LOG" -s "python3 $SRV $PORT" -- bash -c 'exit 7'
  [ "$status" -eq 7 ]
  not listening
}

@test "bug 1: a server writing megabytes of output does not block on a pipe" {
  run with_server -t 15 -p "$PORT" -l "$LOG" -s "python3 $SRV $PORT 2000000" -- true
  [ "$status" -eq 0 ]
  [ "$(wc -c < "$LOG")" -ge 2000000 ]
}

@test "bug 2: a server launched through a shell wrapper leaves no listener" {
  run with_server -p "$PORT" -l "$LOG" -s "sh -c 'python3 $SRV $PORT; true'" -- true
  [ "$status" -eq 0 ]
  sleep 0.3
  not listening
  not pgrep -f "$SRV"
}

@test "bug 3: refuses to start when another process already holds the port" {
  python3 - "$PORT" <<'PY' &
import socket, sys, time
s = socket.socket(); s.bind(("127.0.0.1", int(sys.argv[1]))); s.listen(1); time.sleep(30)
PY
  holder=$!
  sleep 0.5
  run with_server -p "$PORT" -l "$LOG" -s "python3 $SRV $PORT" -- echo should-not-run
  kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null || true
  [ "$status" -ne 0 ]
  [[ "$output" == *"already in use"* ]] || false
  [[ "$output" != *should-not-run* ]] || false
}

@test "bug 4: a server that dies early fails fast with its log tail" {
  start=$SECONDS
  run with_server -t 30 -p "$PORT" -l "$LOG" \
    -s "bash -c 'echo boom-from-server >&2; exit 3'" -- echo should-not-run
  [ "$status" -ne 0 ]
  [ $((SECONDS - start)) -lt 10 ]
  [[ "$output" == *"exited before"* ]] || false
  [[ "$output" == *boom-from-server* ]] || false
  [[ "$output" != *should-not-run* ]] || false
}

@test "times out with a clear message when the server never listens" {
  run with_server -t 2 -p "$PORT" -l "$LOG" -s "sleep 30" -- echo should-not-run
  [ "$status" -ne 0 ]
  [[ "$output" == *"did not accept"* ]] || false
}

@test "a TERM delivered mid-command still stops the server" {
  ( with_server -p "$PORT" -l "$LOG" -s "python3 $SRV $PORT" -- bash -c "echo \$\$ > $PIDFILE; exec sleep 37" ) &
  wrapper=$!
  for _ in $(seq 50); do listening && break; sleep 0.1; done
  listening
  sleep 0.3
  kill -0 "$(cat "$PIDFILE")"
  kill -TERM "$wrapper"
  wait "$wrapper" 2>/dev/null || true
  sleep 0.5
  not listening
  not kill -0 "$(cat "$PIDFILE")"
}

@test "caller's job control state is preserved (on stays on, off stays off)" {
  run bash -c "source '$REPO_ROOT/scripts/lib/with-server.sh'; set -m
    with_server -p $PORT -l '$LOG' -s 'python3 $SRV $PORT' -- true; [[ \$- == *m* ]] && echo on"
  [ "${lines[${#lines[@]}-1]}" = on ]
  run bash -c "source '$REPO_ROOT/scripts/lib/with-server.sh'; set +m
    with_server -p $PORT -l '$LOG' -s 'python3 $SRV $PORT' -- true; [[ \$- == *m* ]] && echo on || echo off"
  [ "${lines[${#lines[@]}-1]}" = off ]
}

@test "caller's INT/TERM traps survive the call" {
  run bash -c "source '$REPO_ROOT/scripts/lib/with-server.sh'; trap 'echo mine' TERM
    with_server -p $PORT -l '$LOG' -s 'python3 $SRV $PORT' -- true; trap -p TERM"
  [[ "$output" == *"echo mine"* ]] || false
}

@test "rejects a non-numeric timeout with a usage error" {
  run with_server -t abc -p "$PORT" -l "$LOG" -s "sleep 1" -- true
  [ "$status" -eq 2 ]
  [[ "$output" == *usage* ]] || false
}

@test "usage error when required options are missing" {
  run with_server -p "$PORT" -- true
  [ "$status" -eq 2 ]
  [[ "$output" == *usage* ]] || false
}

@test "an option missing its value is a usage error, not a hang" {
  run timeout 10 bash -c 'source "$1"; with_server -p 1234 -l /dev/null -s' _ "$REPO_ROOT/scripts/lib/with-server.sh"
  [ "$status" -eq 2 ]
  [[ "$output" == *usage* ]] || false
}

has_ipv6_loopback() {
  python3 -c 'import socket;s=socket.socket(socket.AF_INET6);s.bind(("::1",0))' 2>/dev/null
}

v6_server() {  # $1 = file to write; server bound to ::1 only
  cat > "$1" <<'PY'
import socket, sys
s = socket.socket(socket.AF_INET6); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("::1", int(sys.argv[1]))); s.listen(8)
while True:
    c, _ = s.accept(); c.close()
PY
}

@test "a server bound only to ::1 is seen as ready" {
  has_ipv6_loopback || skip "no IPv6 loopback on this machine"
  v6_server "$SRV"
  run with_server -t 10 -p "$PORT" -l "$LOG" -s "python3 $SRV $PORT" -- true
  [ "$status" -eq 0 ]
}

@test "a ::1 listener already on the port is refused as in use" {
  has_ipv6_loopback || skip "no IPv6 loopback on this machine"
  v6_server "$SRV"
  python3 "$SRV" "$PORT" & local pid=$!
  sleep 0.5
  run with_server -t 5 -p "$PORT" -l "$LOG" -s "sleep 30" -- echo should-not-run
  kill "$pid" 2>/dev/null || true
  [ "$status" -eq 1 ]
  [[ "$output" == *"already in use"* ]] || false
}
