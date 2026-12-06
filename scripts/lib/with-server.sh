#!/usr/bin/env bash
# with-server.sh — run a command against a server that is started, awaited and
# always stopped. Bash plus /dev/tcp only. Tested in tests/with-server.bats.
#
#   with_server [-t SECONDS] -p PORT -l LOGFILE -s "SERVER CMD" -- CMD [ARGS...]
#
# Behaviour (each line fixes a known bug of the upstream with_server.py):
#   - server stdout/stderr go to LOGFILE, never an unread pipe (no full-pipe stall)
#   - the server runs in its own process group and the whole group is killed on
#     exit, failure or INT/TERM/HUP, so shell wrappers leak nothing
#   - refuses to start if PORT already accepts connections, so readiness can
#     only mean our server is listening
#   - readiness polls PORT but checks the server is still alive on every tick,
#     so an early death fails at once with the log tail
# Exit status is CMD's, or 1 for a server problem, 2 for bad usage.

_ws_port_open() { (exec 3<>"/dev/tcp/127.0.0.1/$1") 2>/dev/null; }

# _ws_stop_group <pgid> — TERM the group, then KILL whatever is left.
_ws_stop_group() {
  local pgid="$1" i
  kill -TERM -- "-$pgid" 2>/dev/null || return 0
  for i in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 -- "-$pgid" 2>/dev/null || return 0
    sleep 0.1
  done
  kill -KILL -- "-$pgid" 2>/dev/null || true
}

with_server() {
  local timeout=30 port="" log="" server="" opt
  while [ $# -gt 0 ]; do
    case "$1" in
      -t) timeout="$2"; shift 2 ;;
      -p) port="$2"; shift 2 ;;
      -l) log="$2"; shift 2 ;;
      -s) server="$2"; shift 2 ;;
      --) shift; break ;;
      *) break ;;
    esac
  done
  if [ -z "$port" ] || [ -z "$log" ] || [ -z "$server" ] || [ $# -eq 0 ]; then
    echo "usage: with_server [-t SECONDS] -p PORT -l LOGFILE -s 'SERVER CMD' -- CMD [ARGS...]" >&2
    return 2
  fi

  if _ws_port_open "$port"; then
    echo "with_server: port $port is already in use; refusing to start (another process would pass the readiness check)" >&2
    return 1
  fi

  : > "$log"
  local spid cpid rc=0
  # Job control gives the background server its own process group (pgid == pid).
  set -m
  bash -c "$server" >"$log" 2>&1 </dev/null &
  spid=$!
  set +m

  # shellcheck disable=SC2064
  trap "[ -n \"$cpid\" ] && kill \"$cpid\" 2>/dev/null; _ws_stop_group $spid; trap - INT TERM HUP; return 143" INT TERM HUP

  local deadline=$((SECONDS + timeout)) ready=0
  while [ "$SECONDS" -le "$deadline" ]; do
    if ! kill -0 "$spid" 2>/dev/null; then
      echo "with_server: server exited before port $port accepted connections; log tail ($log):" >&2
      tail -n 20 "$log" >&2
      _ws_stop_group "$spid"; trap - INT TERM HUP
      return 1
    fi
    if _ws_port_open "$port"; then ready=1; break; fi
    sleep 0.1
  done
  if [ "$ready" -ne 1 ]; then
    echo "with_server: server did not accept connections on port $port within ${timeout}s; log tail ($log):" >&2
    tail -n 20 "$log" >&2
    _ws_stop_group "$spid"; trap - INT TERM HUP
    return 1
  fi

  # Run the command in the background and wait, so a signal fires the trap now
  # instead of after a long foreground command finishes.
  "$@" <&0 &
  cpid=$!
  wait "$cpid" || rc=$?
  _ws_stop_group "$spid"
  trap - INT TERM HUP
  return "$rc"
}
