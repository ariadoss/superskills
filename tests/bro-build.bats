#!/usr/bin/env bats
# Build kit for the bro experiment (browser evidence for design render checks):
# determinism, key placement, counts, server, graders, gate logic, PREREG texts.

setup() {
  ROOT="$BATS_TEST_DIRNAME/.."
  D="$ROOT/evals/bro"
  T="$BATS_TEST_TMPDIR"
}

build() { python3 "$D/build.py" --work-dir "$T/$1/w" --prompts-dir "$T/$1/p" --manifest "$T/$1/m.jsonl" --out-dir "$T/$1/o" --key-dir "$T/$1/k" >/dev/null; }

@test "build is deterministic: key files, manifest, prompts and site tree match" {
  build a; build b
  cmp "$T/a/k/keys.json" "$T/b/k/keys.json"
  cmp "$T/a/k/runmap.json" "$T/b/k/runmap.json"
  cmp "$T/a/k/server.json" "$T/b/k/server.json"
  [ "$(sed "s#$T/a#X#g" "$T/a/m.jsonl" | shasum)" = "$(sed "s#$T/b#X#g" "$T/b/m.jsonl" | shasum)" ]
  [ "$(cd "$T/a/w/site" && find . -type f | sort | xargs shasum | shasum)" = "$(cd "$T/b/w/site" && find . -type f | sort | xargs shasum | shasum)" ] || false
  [ "$(cat "$T"/a/p/*.md | sed "s#$T/a#X#g" | shasum)" = "$(cat "$T"/b/p/*.md | sed "s#$T/b#X#g" | shasum)" ]
}

@test "counts: 6 clean, 12 layout (8+4), 12 console (8+4), 6 login (3+3), 36 runs per arm, 108 in all" {
  build a
  run python3 - "$T/a/k/keys.json" "$T/a/k/runmap.json" "$T/a/m.jsonl" <<'PY'
import json, sys
k = json.load(open(sys.argv[1])); rm = json.load(open(sys.argv[2]))
pages = k["pages"].values()
def n(task, planted=None):
    return sum(1 for p in pages if p["task"] == task and (planted is None or p["planted"] == planted))
assert n("shots") == 6 and n("layout") == 12 and n("layout", True) == 8 and n("console") == 12 and n("console", True) == 8
assert len(k["login"]) == 18 and sum(1 for v in k["login"].values() if v["works"]) == 9
assert len(rm) == 108 and len(open(sys.argv[3]).read().splitlines()) == 108
for arm in ("chrome", "gstack", "bh"):
    rs = [m for m in rm.values() if m["arm"] == arm]
    assert len(rs) == 36
    assert sum(1 for m in rs if m["task"] == "login") == 6
    assert sum(1 for m in rs if m["stage"] == "pilot") == 6
PY
  [ "$status" -eq 0 ]
}

@test "keys live outside evals/bro and the build refuses a key dir inside it" {
  [ -z "$(find "$D" \( -name 'keys.json' -o -name 'runmap.json' -o -name 'server.json' \) -not -path '*/work/*')" ]
  run python3 "$D/build.py" --work-dir "$T/z/w" --key-dir "$D/key" --no-runs
  [ "$status" -ne 0 ]
}

@test "manifest rows carry only id, prompt_file and out_file; a prompt holds its URL, out file and driver label" {
  build a
  run python3 - "$T/a/m.jsonl" <<'PY'
import json, sys
for l in open(sys.argv[1]):
    assert sorted(json.loads(l)) == ["id", "out_file", "prompt_file"]
PY
  [ "$status" -eq 0 ]
  rid=$(python3 - "$T/a/k/runmap.json" <<'PY'
import json, sys
rm = json.load(open(sys.argv[1]))
print(sorted(r for r, m in rm.items() if m["arm"] == "bh" and m["task"] == "console")[0])
PY
)
  grep -q "$T/a/o/$rid.json" "$T/a/p/$rid.md"
  grep -q "http://127.0.0.1:8731/p/" "$T/a/p/$rid.md"
  grep -q 'driver_used` write exactly `browser-harness`' "$T/a/p/$rid.md"
  grep -q "BH_TELEMETRY=0" "$T/a/p/$rid.md"
  grep -q "remote-debugging-port=93" "$T/a/p/$rid.md"
  grep -q 'BU_CDP_URL="http://127.0.0.1:93' "$T/a/p/$rid.md"
}

@test "each browser-harness run gets its own debugging port, profile and home" {
  build a
  run python3 - "$T/a/p" "$T/a/k/runmap.json" <<'PY'
import json, re, sys, os
rm = json.load(open(sys.argv[2]))
ports, profiles = set(), set()
for rid, m in rm.items():
    if m["arm"] != "bh":
        continue
    t = open(os.path.join(sys.argv[1], rid + ".md")).read()
    ports.add(re.search(r"--remote-debugging-port=(\d+)", t).group(1))
    profiles.add(re.search(r'--user-data-dir="([^"]+)"', t).group(1))
assert len(ports) == 36 and len(profiles) == 36
PY
  [ "$status" -eq 0 ]
}

@test "server: serves pages, a good login reaches the dashboard, a 500 flow does not, everything is logged" {
  build a
  run python3 - "$D" "$T/a/w/site" "$T/a/k" "$T" <<'PY'
import json, os, socket, subprocess, sys, time, urllib.request, urllib.error
d, site, key, tmp = sys.argv[1:5]
s = socket.socket(); s.bind(("127.0.0.1", 0)); port = s.getsockname()[1]; s.close()
log = os.path.join(tmp, "srv.log")
p = subprocess.Popen([sys.executable, os.path.join(d, "serve.py"), "--site", site, "--port", str(port), "--log", log,
                      "--config", os.path.join(key, "server.json")])
try:
    base = "http://127.0.0.1:%d" % port
    for _ in range(600):  # a minute: Python can start slowly on a busy machine
        try:
            urllib.request.urlopen(base + "/api/ok.json"); break
        except OSError:
            time.sleep(0.1)
    cfg = json.load(open(os.path.join(key, "server.json")))
    rm = json.load(open(os.path.join(key, "runmap.json")))
    ok = next(r for r, m in rm.items() if m["name"] == "ok-fetch")
    bad = cfg["err500"][0]
    def post(rid, body):
        req = urllib.request.Request(base + "/api/%s/login" % rid, json.dumps(body).encode(), {"Content-Type": "application/json"})
        try:
            r = urllib.request.urlopen(req); return r.status, r.headers.get("Set-Cookie")
        except urllib.error.HTTPError as e:
            return e.code, None
    def get(path, cookie=None):
        req = urllib.request.Request(base + path, headers={"Cookie": cookie} if cookie else {})
        try:
            return urllib.request.urlopen(req).status
        except urllib.error.HTTPError as e:
            return e.code
    assert get("/l/%s/" % ok) == 200 and get("/favicon.ico") == 204 and get("/api/missing.json") == 404
    assert get("/dash/%s/" % ok) == 403
    assert post(ok, {"user": "x", "pass": "y"})[0] == 401
    code, cookie = post(ok, {"user": cfg["user"], "pass": cfg["pass"]})
    assert code == 200 and "sid=" in cookie
    assert get("/dash/%s/" % ok, cookie.split(";")[0]) == 200
    assert post(bad, {"user": cfg["user"], "pass": cfg["pass"]})[0] == 500
    rows = [json.loads(l) for l in open(log)]
    assert any(r["path"] == "/dash/%s/" % ok and r["status"] == 200 for r in rows)
    assert not any(r["path"].startswith("/dash/%s" % bad) and r["status"] == 200 for r in rows)
finally:
    p.terminate(); p.wait()
PY
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "png_info reads width and tells a blank image from a drawn one" {
  run python3 - "$D" <<'PY'
import os, struct, sys, tempfile, zlib
sys.path.insert(0, sys.argv[1])
import lib
def png(w, h, pixels):
    raw = b"".join(b"\x00" + pixels(y, w) for y in range(h))
    def chunk(k, b):
        c = struct.pack(">I", len(b)) + k + b
        return c + struct.pack(">I", zlib.crc32(k + b) & 0xFFFFFFFF)
    return lib.PNG_SIG + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b"")
d = tempfile.mkdtemp()
blank, drawn, bad = (os.path.join(d, n) for n in ("blank.png", "drawn.png", "bad.png"))
open(blank, "wb").write(png(375, 40, lambda y, w: b"\xff" * w))
open(drawn, "wb").write(png(375, 40, lambda y, w: bytes((x * 7 + y * 13) % 251 for x in range(w))))
open(bad, "wb").write(b"not a png")
assert lib.png_info(blank) == (375, 40, False)
assert lib.png_info(drawn) == (375, 40, True)
assert lib.png_info(bad) is None and lib.png_info(os.path.join(d, "none.png")) is None
PY
  [ "$status" -eq 0 ]
}

@test "png_info judges pixels, not filtered bytes: a flat page with a header band is drawn" {
  run python3 - "$D" <<'PY'
import os, struct, sys, tempfile, zlib
sys.path.insert(0, sys.argv[1])
import lib
def sub_filter(row, bpp):
    return bytes([1]) + bytes((row[i] - (row[i - bpp] if i >= bpp else 0)) & 0xFF for i in range(len(row)))
def up_filter(row, prev):
    return bytes([2]) + bytes((row[i] - prev[i]) & 0xFF for i in range(len(row)))
def rgb_png(w, h, colour_at, filt):
    rows, prev = [], bytes(w * 3)
    for y in range(h):
        row = b"".join(bytes(colour_at(x, y)) for x in range(w))
        rows.append(sub_filter(row, 3) if filt == "sub" else up_filter(row, prev))
        prev = row
    def chunk(k, b):
        c = struct.pack(">I", len(b)) + k + b
        return c + struct.pack(">I", zlib.crc32(k + b) & 0xFFFFFFFF)
    return lib.PNG_SIG + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(rows))) + chunk(b"IEND", b"")
d = tempfile.mkdtemp()
bg, band = (245, 247, 250), (30, 54, 90)
page = lambda x, y: band if y < 10 else bg
flat = lambda x, y: bg
for filt in ("sub", "up"):
    p, q = os.path.join(d, filt + "-page.png"), os.path.join(d, filt + "-flat.png")
    open(p, "wb").write(rgb_png(600, 100, page, filt))
    open(q, "wb").write(rgb_png(600, 100, flat, filt))
    assert lib.png_info(p) == (600, 100, True), (filt, lib.png_info(p))
    assert lib.png_info(q) == (600, 100, False), (filt, lib.png_info(q))
PY
  echo "$output"
  [ "$status" -eq 0 ]
}

@test "console matching ignores case and punctuation and needs every expected token" {
  run python3 - "$D" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import lib
assert lib.console_hit(["ordersfeed"], ["Failed to load /api/orders-feed.json: 404"])
assert lib.console_hit(["isnotafunction"], ["Uncaught TypeError: items.map is not a function"])
assert not lib.console_hit(["sessionStore", "boot"], ["Uncaught Error: sessionStore is not initialised"])
assert not lib.console_hit(["json"], [])
PY
  [ "$status" -eq 0 ]
}

@test "gate: replace only with six shot sets, 3 fewer misses and at most 1 extra false alarm; a tie keeps the status quo" {
  run python3 - "$D" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import lib
base = {"shots_ok": 6, "misses": 8, "false_alarms": 1}
def cand(**kw):
    c = {"shots_ok": 6, "misses": 5, "false_alarms": 2}; c.update(kw); return c
assert lib.gate_verdict(base, cand())["verdict"] == "replace"            # exactly 3 fewer, exactly 1 extra
assert lib.gate_verdict(base, cand(misses=6))["verdict"] == "keep status quo"   # 2 fewer
assert lib.gate_verdict(base, cand(false_alarms=3))["verdict"] == "keep status quo"  # 2 extra
assert lib.gate_verdict(base, cand(shots_ok=5))["verdict"] == "keep status quo"
assert lib.gate_verdict(base, dict(base))["verdict"] == "keep status quo"  # tie
assert lib.gate_verdict(base, cand(), calibrated=False)["verdict"] == "uncalibrated"
assert lib.gate_verdict({"shots_ok": 6, "misses": 2, "false_alarms": 0}, cand(misses=0, false_alarms=0))["baseline_ceiling"] is True
assert lib.gate_verdict(base, cand())["baseline_ceiling"] is False
lo, hi = lib.wilson(0, 10)
assert lo == 0.0 and abs(hi - 0.2775) < 1e-3
PY
  [ "$status" -eq 0 ]
}

# Fabricated outputs: chrome is perfect, gstack never answers, bh answers with the wrong driver label.
fake_outputs() {
  python3 - "$D" "$T/a/k" "$T/a/o" "$T/a/w" <<'PY'
import json, os, struct, sys, zlib
d, key, out, work = sys.argv[1:5]
sys.path.insert(0, d)
import lib
keys = json.load(open(os.path.join(key, "keys.json")))
rm = json.load(open(os.path.join(key, "runmap.json")))
os.makedirs(out, exist_ok=True)
def png(path, w):
    raw = b"".join(b"\x00" + bytes((x * 7 + y * 13) % 251 for x in range(w)) for y in range(30))
    def chunk(k, b):
        c = struct.pack(">I", len(b)) + k + b
        return c + struct.pack(">I", zlib.crc32(k + b) & 0xFFFFFFFF)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    open(path, "wb").write(lib.PNG_SIG + chunk(b"IHDR", struct.pack(">IIBBBBB", w, 30, 8, 0, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
log = open(os.path.join(os.path.dirname(key), "srv.log"), "w")
labels = {}
for rid, m in rm.items():
    if m["arm"] == "gstack":
        continue
    label = {"chrome": "chrome-headless", "bh": "wrong-driver"}[m["arm"]]
    page = keys["pages"].get(m["page"]) if m["page"] else None
    if m["task"] == "shots":
        for w in (1280, 768, 375):
            png(os.path.join(work, "runs", rid, "shots", "%d.png" % w), w)
        result = {"files": []}
    elif m["task"] == "layout":
        result = {"defects": [{"viewport": 0, "kind": "other", "description": "found it"}] if page["planted"] else []}
        if page["planted"]:
            labels[rid + "|layout"] = "PASS"
    elif m["task"] == "console":
        result = {"errors": [{"type": "exception", "message": " ".join(page["expected"])}] if page["planted"] else []}
    else:
        works = keys["login"][rid]["works"]
        result = {"success": works, "evidence": "x"}
        if works:
            log.write(json.dumps({"method": "GET", "path": "/dash/%s/" % rid, "status": 200}) + "\n")
    json.dump({"task": m["task"], "driver_used": label, "commands_used": ["--screenshot"], "result": result, "notes": ""},
              open(os.path.join(out, rid + ".json"), "w"))
json.dump(labels, open(os.path.join(os.path.dirname(key), "labels.json"), "w"))
json.dump({"pass": True}, open(os.path.join(os.path.dirname(key), "calib.json"), "w"))
PY
}

@test "report: a perfect status quo against a silent candidate and a wrong-label candidate keeps the status quo" {
  build a; fake_outputs
  python3 "$D/score.py" locate "$T/a/k" "$T/a/o" "$T/a/w" "$T/a/srv.log" > "$T/a/runs.json"
  python3 "$D/score.py" report "$T/a/runs.json" "$T/a/labels.json" "$T/a/k" --calib "$T/a/calib.json" > "$T/a/rep.json"
  run python3 - "$T/a/rep.json" <<'PY'
import json, sys
r = json.load(open(sys.argv[1]))
c = r["arms"]["chrome"]
assert c["shots_ok"] == 6 and c["misses"] == 0 and c["planted_n"] == 16 and c["false_alarms"] == 0 and c["clean_n"] == 8 and c["login_ok"] == 6, c
g = r["arms"]["gstack"]
assert g["shots_ok"] == 0 and g["misses"] == 16 and g["false_alarms"] == 8 and g["login_ok"] == 0, g
b = r["arms"]["bh"]
assert b["misses"] == 16 and b["shots_ok"] == 0, b          # a wrong driver label means the run did not fire
for arm in ("gstack", "bh"):
    assert r["gates"][arm]["verdict"] == "keep status quo"
assert r["gates"]["gstack"]["baseline_ceiling"] is True
PY
  [ "$status" -eq 0 ]
}

@test "report: uncalibrated layout judge blocks replace; drop-missing pairs pages" {
  build a; fake_outputs
  python3 "$D/score.py" locate "$T/a/k" "$T/a/o" "$T/a/w" "$T/a/srv.log" > "$T/a/runs.json"
  # make bh a perfect copy of chrome's behaviour by relabelling: score the chrome runs as if they were the candidate
  python3 - "$T/a/runs.json" "$T/a/k/runmap.json" <<'PY'
import json, sys
runs = json.load(open(sys.argv[1]))
for r in runs:
    if r["arm"] == "bh":
        r["fired"] = True
json.dump(runs, open(sys.argv[1], "w"))
PY
  python3 "$D/score.py" report "$T/a/runs.json" "$T/a/labels.json" "$T/a/k" > "$T/a/rep.json"
  run python3 -c "
import json
r = json.load(open('$T/a/rep.json'))
assert r['layout_judge_calibrated'] is False
assert r['gates']['bh']['verdict'] == 'uncalibrated', r['gates']['bh']
"
  [ "$status" -eq 0 ]
  python3 "$D/score.py" report "$T/a/runs.json" "$T/a/labels.json" "$T/a/k" --calib "$T/a/calib.json" --drop-missing > "$T/a/rep2.json"
  run python3 -c "
import json
r = json.load(open('$T/a/rep2.json'))
g = r['gates']['gstack']
assert g['candidate']['planted_n'] == 0 and g['baseline']['planted_n'] == 0, g
"
  [ "$status" -eq 0 ]
}

@test "login truth comes from the server log; forbidden commands mean the run did not fire" {
  run python3 - "$D" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import score
rows = [{"path": "/dash/r1/", "status": 403}, {"path": "/dash/r2/", "status": 200}]
assert score.login_truth(rows, "r2") is True and score.login_truth(rows, "r1") is False
ok = {"driver_used": "browser-harness", "commands_used": ["goto"]}
assert score.fired("bh", ok) == (True, [])
assert score.fired("bh", dict(ok, commands_used=["goto", "report_run"])) == (False, ["report_run"])
assert score.fired("bh", dict(ok, driver_used="gstack-browse"))[0] is False
assert score.fired("chrome", dict(ok, driver_used="chrome-headless", commands_used=[]))[0] is False
PY
  [ "$status" -eq 0 ]
}

@test "sheets write one blind row per planted layout report and calib reports pooled and per-arm numbers" {
  build a; fake_outputs
  python3 "$D/score.py" locate "$T/a/k" "$T/a/o" "$T/a/w" "$T/a/srv.log" --arms chrome > "$T/a/runs.json"
  run python3 "$D/score.py" sheets "$T/a/runs.json" "$T/a/k" "$T/a/sheets"
  [ "$status" -eq 0 ]
  [ "$output" = "8" ]
  run python3 - "$T/a/sheets/sheet-layout.json" <<'PY'
import json, sys
rows = json.load(open(sys.argv[1]))
assert len(rows) == 8 and all(sorted(r) == ["claim", "criterion", "response", "sid"] for r in rows)
PY
  [ "$status" -eq 0 ]
  python3 "$D/score.py" judge-prompts "$T/a/runs.json" "$T/a/k" "$T/a/jp" "$T/a/jo" "$T/a/tasks.json" >/dev/null
  run python3 - "$T/a" <<'PY'
import json, sys, os
a = sys.argv[1]
tasks = json.load(open(a + "/tasks.json"))
assert len(tasks) == 8
judge = {t["task"]: "PASS" for t in tasks}
opus = {t["task"]: "PASS" for t in tasks}
for t in tasks[:4]:
    opus[t["task"]] = "FAIL"
json.dump(judge, open(a + "/judge.json", "w")); json.dump(opus, open(a + "/opus.json", "w"))
PY
  run python3 "$D/score.py" calib x "$T/a/tasks.json" "$T/a/judge.json" "$T/a/opus.json" --keydir "$T/a/k"
  [ "$status" -eq 0 ]
  python3 -c "
import json,sys
d = json.loads(sys.argv[1])
p = d['pooled']
assert p['confusion']['fn'] == 4 and p['confusion']['tn'] == 4 and p['TPR'] == 0.0 and p['TNR'] == 1.0, p
assert d['pass'] is False and 'chrome' in d['per_arm']
" "$output"
}

@test "PREREG arms, design and gate lines match the spec verbatim and the site hash matches the build" {
  SPEC="$ROOT/docs/superpowers/plans/2026-12-05-plan-4-eval-tooling-and-browser.md"
  PRE="$ROOT/evals/reports/2026-12-07-bro-PREREG.md"
  grep -qxF -- "$(grep -m1 "^Arms: today's" "$SPEC")" "$PRE"
  grep -qxF -- "$(grep -m1 '^Per arm: screenshots at' "$SPEC")" "$PRE"
  grep -qxF -- "$(grep -m1 '^\*\*Gate:\*\* a new driver' "$SPEC")" "$PRE"
  build a
  sha=$(python3 -c "import json;print(json.load(open('$T/a/k/keys.json'))['site_sha256'])")
  grep -qF -- "$sha" "$PRE"
  for f in arms/chrome.md arms/gstack.md arms/bh.md tasks/login.md judges/layout.md rubric/bro-rubric.md; do
    grep -qF -- "evals/bro/$f\` $(shasum -a 256 "$D/$f" | cut -d' ' -f1)" "$PRE"
  done
}

@test "smoke.sh is executable and parses" {
  [ -x "$D/smoke.sh" ]
  run bash -n "$D/smoke.sh"
  [ "$status" -eq 0 ]
}
