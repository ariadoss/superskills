#!/usr/bin/env bash
# Driver smoke test: each driver takes one 375px screenshot of a fixture page.
# Run by the controller before any arm, never by the build. Usage: smoke.sh [chrome] [gstack] [bh]   (default: all three)
# Exit status is the number of drivers that failed. Prints one PASS/FAIL line per driver.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
B="$HOME/.claude/skills/gstack/browse/dist/browse"
BH="$HOME/.superskills-eval-tools/bh-venv/bin/browser-harness"
TMP="$(mktemp -d)"
PIDS=()
cleanup() { for p in "${PIDS[@]:-}"; do [ -n "$p" ] && { kill "$p" 2>/dev/null; wait "$p" 2>/dev/null; }; done; rm -rf "$TMP"; }
trap cleanup EXIT

python3 "$HERE/build.py" --work-dir "$TMP/w" --key-dir "$TMP/k" --no-runs >/dev/null || { echo "FAIL build"; exit 1; }
PORT="$(python3 -c 'import socket;s=socket.socket();s.bind(("127.0.0.1",0));print(s.getsockname()[1])')"
python3 "$HERE/serve.py" --site "$TMP/w/site" --port "$PORT" --log "$TMP/log.jsonl" --config "$TMP/k/server.json" &
PIDS+=($!)
for _ in $(seq 1 50); do curl -fs "http://127.0.0.1:$PORT/smoke/" >/dev/null 2>&1 && break; sleep 0.1; done
URL="http://127.0.0.1:$PORT/smoke/"

width_ok() {  # file expected-width -> 0 when a non-blank PNG of exactly that width
  python3 - "$1" "$2" "$HERE" <<'PY'
import sys
sys.path.insert(0, sys.argv[3])
import lib
info = lib.png_info(sys.argv[1])
print("   png:", info)
sys.exit(0 if info and info[0] == int(sys.argv[2]) and info[2] else 1)
PY
}
fails=0
report() { if [ "$2" -eq 0 ]; then echo "PASS $1"; else echo "FAIL $1 ($3)"; fails=$((fails + 1)); fi; }

smoke_chrome() {
  [ -x "$CHROME" ] || return 2
  "$CHROME" --headless=new --disable-gpu --screenshot="$TMP/chrome.png" --window-size=375,800 "$URL" >/dev/null 2>&1
  width_ok "$TMP/chrome.png" 375
}
smoke_gstack() {
  [ -x "$B" ] || return 2
  export BROWSE_SESSION="bro-smoke"
  "$B" goto "$URL" >/dev/null 2>&1 && "$B" viewport 375x800 >/dev/null 2>&1 && "$B" screenshot --viewport "$TMP/gstack.png" >/dev/null 2>&1
  width_ok "$TMP/gstack.png" 375
}
smoke_bh() {
  [ -x "$BH" ] || return 2
  local cdp=9399 profile="$TMP/profile"
  mkdir -p "$profile" "$TMP/bhhome"
  "$CHROME" --headless=new --disable-gpu --remote-debugging-port=$cdp --user-data-dir="$profile" --no-first-run \
    --no-default-browser-check about:blank >/dev/null 2>&1 &
  local cpid=$!
  PIDS+=($cpid)
  for _ in $(seq 1 50); do curl -fs "http://127.0.0.1:$cdp/json/version" >/dev/null 2>&1 && break; sleep 0.2; done
  export BH_TELEMETRY=0 BH_OWNER=bro-smoke BH_HOME="$TMP/bhhome" BU_CDP_URL="http://127.0.0.1:$cdp"
  # Helper names confirmed against browser-harness 0.1.15 helpers.py (capture_screenshot, not screenshot).
  # Override the snippet with BRO_BH_SNIPPET (python source, may use $URL and $OUT) if the names differ.
  local snippet="${BRO_BH_SNIPPET:-new_tab(\"$URL\")
wait_for_load()
capture_screenshot(\"$TMP/bh.png\")}"
  printf '%s\n' "$snippet" | "$BH" >/dev/null 2>&1
  local rc=$?
  kill "$cpid" 2>/dev/null
  [ $rc -eq 0 ] || return 1
  # viewport width of this shot is whatever bh gives; the smoke only needs a non-blank PNG that opens
  python3 - "$TMP/bh.png" "$HERE" <<'PY'
import sys
sys.path.insert(0, sys.argv[2])
import lib
info = lib.png_info(sys.argv[1])
print("   png:", info)
sys.exit(0 if info and info[2] else 1)
PY
}

want=("$@"); [ ${#want[@]} -eq 0 ] && want=(chrome gstack bh)
for d in "${want[@]}"; do
  "smoke_$d"; rc=$?
  if [ $rc -eq 2 ]; then report "$d" 1 "driver not installed"; else report "$d" $rc "no non-blank PNG of the right width"; fi
done
exit $fails
