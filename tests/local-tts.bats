#!/usr/bin/env bats
# local_tts.py and align.py: the free local voiceover used when there is no
# ElevenLabs key. Hermetic: uv, curl, the speech generator and whisper are all
# fakes, the model files are a few bytes each, and nothing is downloaded or
# installed. ffmpeg and ffprobe are real only in the tests that generate audio.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
  TOOLS="$REPO_ROOT/marketing-skills/content/video-editing/skills/local-tts/tools"
  FIX="$BATS_TEST_DIRNAME/fixtures/local-tts"
  T="$BATS_TEST_TMPDIR"
  export LOCAL_MEDIA_HOME="$T/media home"
  export LOCAL_TTS_PLATFORM="Darwin-arm64"
  export LOCAL_TTS_PINS="$T/pins.json"
  unset LOCAL_TTS_GENERATE
  export SERVE="$T/serve" STATE="$T/state" CURL_LOG="$T/curl.log" UV_LOG="$T/uv.log"
  export STUB="$T/stub" MEDIA_STUB="$T/media-stub"
  mkdir -p "$SERVE" "$STATE" "$STUB" "$MEDIA_STUB" "$T/work"

  # Tiny pinned "models": every file is served from $SERVE/<repo>/<path>.
  python3 - <<'PY'
import hashlib, json, os
serve = os.environ["SERVE"]
models = {}
for key, folder, paths in (("preset", "qwen3-tts-preset", ["model.bin", "sub/config.json"]),
                           ("clone", "qwen3-tts-clone", ["model.bin"]),
                           ("whisper", "whisper", ["ggml-small.en.bin"])):
    repo = "org/%s-repo" % key
    files = []
    for path in paths:
        data = ("%s:%s " % (key, path)).encode() * 4
        full = os.path.join(serve, repo, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        open(full, "wb").write(data)
        files.append({"path": path, "size": len(data), "sha256": hashlib.sha256(data).hexdigest()})
    models[key] = {"dir": folder, "repo": repo, "revision": "rev1", "files": files}
json.dump({"python": "3.12", "venv_size": 500000000, "models": models},
          open(os.environ["LOCAL_TTS_PINS"], "w"))
PY

  cat > "$STUB/uv" <<'SH'
#!/bin/bash
echo "$*" >> "$UV_LOG"
if [ "$1" = venv ]; then mkdir -p "${@: -1}/bin"; exit 0; fi
if [ -n "${UV_FAIL:-}" ]; then echo "resolution failed" >&2; exit 1; fi
while [ $# -gt 0 ]; do [ "$1" = --python ] && py="$2"; shift; done
printf '#!/bin/sh\n' > "$(dirname "$py")/mlx_audio.tts.generate"
chmod +x "$(dirname "$py")/mlx_audio.tts.generate"
SH
  cat > "$STUB/curl" <<'SH'
#!/bin/bash
echo "$*" >> "$CURL_LOG"
while [ $# -gt 1 ]; do [ "$1" = -o ] && out="$2"; shift; done
rel="${1#https://huggingface.co/}"; repo="${rel%%/resolve/*}"; path="${rel#*/resolve/rev1/}"
if [ -n "${CURL_BAD:-}" ]; then tr 'a-z' 'A-Z' < "$SERVE/$repo/$path" > "$out"
else cp "$SERVE/$repo/$path" "$out"; fi
SH
  # Stand-ins so --check and --install do not depend on this machine.
  printf '#!/bin/sh\nexit 0\n' > "$MEDIA_STUB/ffmpeg"
  cp "$MEDIA_STUB/ffmpeg" "$MEDIA_STUB/ffprobe"

  # Fake speech generator: a tenth of a second of silence per word.
  cat > "$STUB/generate" <<'PY'
#!/usr/bin/env python3
import json, os, sys, wave
argv = sys.argv[1:]
text = next(a[len("--text="):] for a in argv if a.startswith("--text="))
out = argv[argv.index("--output_path") + 1]
prefix = argv[argv.index("--file_prefix") + 1]
state = os.environ["STATE"]
with open(os.path.join(state, "gen.log"), "a") as log:
    log.write(json.dumps({"argv": argv, "text": text, "env": {
        k: os.environ.get(k) for k in ("HF_HUB_OFFLINE", "HF_HUB_DISABLE_TELEMETRY", "HF_HOME",
                                        "HF_HUB_CACHE", "HUGGINGFACE_HUB_CACHE")}}) + "\n")
open(os.path.join(state, prefix + ".txt"), "w").write(text)
if os.environ.get("GEN_MODE") == "nowav":
    print("Error loading model: boom")
    sys.exit(0)
with wave.open(os.path.join(out, prefix + ".wav"), "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(24000)
    w.writeframes(b"\0\0" * (2400 * len(text.split())))
PY
  # Fake whisper: "hears" the chunk text, evenly spread over the wav.
  cat > "$STUB/whisper-cli" <<'PY'
#!/usr/bin/env python3
import json, os, sys, wave
argv = sys.argv[1:]
if os.environ.get("WHISPER_FAIL"):
    print("whisper: failed to load model", file=sys.stderr)
    sys.exit(1)
prefix = argv[argv.index("-of") + 1]
with wave.open(argv[argv.index("-f") + 1]) as w:
    assert w.getframerate() == 16000 and w.getnchannels() == 1
    ms = w.getnframes() * 1000 // w.getframerate()
text = os.environ.get("WHISPER_HEARD") or open(
    os.path.join(os.environ["STATE"], os.path.basename(prefix) + ".txt")).read()
words = text.split()
step = ms // len(words)
json.dump({"transcription": [{"text": " " + w, "offsets": {"from": i * step, "to": (i + 1) * step}}
                             for i, w in enumerate(words)]}, open(prefix + ".json", "w"))
PY
  chmod +x "$STUB"/* "$MEDIA_STUB"/*
  export WHISPER_CLI="$STUB/whisper-cli"
  export PATH="$STUB:$PATH"
}

tts() { python3 -I "$TOOLS/local_tts.py" "$@"; }
tts_stubbed() { PATH="$MEDIA_STUB:$PATH" python3 -I "$TOOLS/local_tts.py" "$@"; }
# Run python with align importable, without writing __pycache__ into the skill.
alignpy() { python3 -B -c "import sys, json; sys.path.insert(0, '$TOOLS'); import align
$1" "${@:2}"; }

# A ready preset install, minus the venv (LOCAL_TTS_GENERATE stands in for it).
installed() {
  export LOCAL_TTS_GENERATE="$STUB/generate"
  local key
  for key in "preset qwen3-tts-preset" "whisper whisper" "clone qwen3-tts-clone"; do
    set -- $key
    mkdir -p "$LOCAL_MEDIA_HOME/models/$2"
    cp -R "$SERVE/org/$1-repo/." "$LOCAL_MEDIA_HOME/models/$2/"
  done
}
need_ffmpeg() {
  command -v ffmpeg >/dev/null && command -v ffprobe >/dev/null || skip "ffmpeg not installed"
}
generate() {
  tts --text-file "$T/work/in.txt" --out "$T/work/voice.mp3" --words "$T/work/words.json" "$@"
}
generate_from() { tts --text-file "$@"; }

# --- align.py ---------------------------------------------------------------

@test "a sigh is dropped and every script word is heard, in order" {
  alignpy '
script = open(sys.argv[1]).read()
words, n = align.align(script, align.whisper_words(json.load(open(sys.argv[2]))))
assert [w[0] for w in words] == script.split()
assert n == len(words), (n, len(words))
assert words[0][1] >= 1.8, words[0]
flat = [t for w in words for t in w[1:]]
assert flat == sorted(flat), flat
' "$FIX/script.txt" "$FIX/whisper-sigh.json"
}

@test "digits and hyphenated words keep the script spelling and match" {
  alignpy '
script = open(sys.argv[1]).read()
words, n = align.align(script, align.whisper_words(json.load(open(sys.argv[2]))))
got = {w[0]: w[1:] for w in words}
assert n == len(script.split()), n
assert got["12"] == [7.75, 8.44], got["12"]
assert got["word-by-word"] == [9.99, 10.8], got["word-by-word"]
assert align.align("I have twenty-one cats", [("I", 0, 1), ("have", 1, 2), ("21", 2, 3), ("cats", 3, 4)])[1] == 4
assert align.align("999,999", [("999999", 0, 1)])[1] == 1
' "$FIX/script.txt" "$FIX/whisper-clean.json"
}

@test "a misheard word keeps its spelling and sits between its neighbours" {
  alignpy '
words, n = align.align("the quick fox", [("the", 0, 1), ("thick", 1.2, 1.8), ("fox", 2, 3)])
assert n == 2 and words == [["the", 0, 1], ["quick", 1.2, 1.8], ["fox", 2, 3]], words
words, n = align.align("a really big dog", [("a", 0, 1), ("dog", 3, 4)])
assert n == 2, n
assert words[1][1] == 1 and words[2][2] == 3 and words[1][2] == words[2][1], words
assert words[1][2] - words[1][1] > words[2][2] - words[2][1], words
'
}

@test "split contractions, spanning brackets and curly apostrophes" {
  alignpy '
def item(text, a, b):
    return {"text": text, "offsets": {"from": a, "to": b}}
heard = align.whisper_words({"transcription": [
    item("", 0, 0), item(" [BLANK_AUDIO]", 0, 100), item(" (clears", 100, 200), item(" throat)", 200, 300),
    item(" I", 300, 400), item(" don", 400, 500), item("\u0027t", 500, 600), item(" (laughs", 600, 700)]})
assert [h[0] for h in heard][:2] == ["I", "don\u0027t"], heard
assert heard[1][1:] == (0.4, 0.6), heard
assert "clears" not in str(heard) and "BLANK" not in str(heard), heard
assert align.align("I don\u2019t", heard)[1] == 2
'
}

@test "nothing matched, an empty heard list and a punctuation-only word do not break timing" {
  alignpy '
def ordered(words):
    flat = [t for w in words for t in w[1:]]
    return flat == sorted(flat)
words, n = align.align("alpha beta", [("zz", 1, 2), ("qq", 2, 3)])
assert n == 0 and words[0][1] == 1 and words[1][2] == 3 and ordered(words), words
words, n = align.align("alpha ... beta", [])
assert n == 0 and [w[0] for w in words] == ["alpha", "...", "beta"] and ordered(words), words
words, n = align.align("well - yes", [("well", 0, 1), ("yes", 2, 3)])
assert n == 3 and words[1] == ["-", 1, 1], words
words, n = align.align("um hello there bye", [("hello", 1, 2), ("there", 2, 3)])
assert ordered(words) and words[0][1:] == [1, 1] and words[3][1:] == [3, 3], words
words, n = align.align("one two", [("one", 2, 3), ("two", 1, 1.5)])
assert ordered(words), words
'
}

@test "the reply alignment gives words.json back through upstream's words_from_alignment" {
  alignpy '
# from MengTo/Skills html-reel/scripts/vo-words.py: a word is a run of
# non-space characters, from its first char start to its last char end.
def words_from_alignment(al):
    words, cur, start, end = [], "", None, None
    for ch, s, e in zip(al["characters"], al["character_start_times_seconds"], al["character_end_times_seconds"]):
        if ch.isspace():
            if cur:
                words.append([cur, round(start, 3), round(end, 3)])
            cur, start = "", None
            continue
        if start is None:
            start = s
        cur, end = cur + ch, e
    if cur:
        words.append([cur, round(start, 3), round(end, 3)])
    return words

script = open(sys.argv[1]).read()
words, _ = align.align(script, align.whisper_words(json.load(open(sys.argv[2]))))
al = align.reply(words)["alignment"]
assert "".join(al["characters"]) == " ".join(script.split())
assert len(al["characters"]) == len(al["character_start_times_seconds"]) == len(al["character_end_times_seconds"])
assert words_from_alignment(al) == words
' "$FIX/script.txt" "$FIX/whisper-sigh.json"
}

# --- check ------------------------------------------------------------------

@test "--check with nothing installed exits 3, prints the size and creates nothing" {
  run tts_stubbed --check
  [ "$status" -eq 3 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"venv: missing"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"qwen3-tts-preset: missing"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"to download: 0.50 GB"* ]] || { echo "$output"; return 1; }
  [[ "$output" != *"qwen3-tts-clone"* ]] || { echo "$output"; return 1; }
  [ ! -e "$LOCAL_MEDIA_HOME" ]
}

@test "--check is 0 when everything is right and 3 on a same-size corrupt file" {
  installed
  run tts_stubbed --check
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"to download: 0.00 GB"* ]] || { echo "$output"; return 1; }
  f="$LOCAL_MEDIA_HOME/models/qwen3-tts-preset/model.bin"
  tr 'a-z' 'A-Z' < "$f" > "$f.x" && mv "$f.x" "$f"
  run tts_stubbed --check
  [ "$status" -eq 3 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"qwen3-tts-preset: bad hash"* ]] || { echo "$output"; return 1; }
  run tts_stubbed --check --clone
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

# --- install ----------------------------------------------------------------

@test "--install fetches the preset set, ends ready, and fetches nothing the second time" {
  run tts_stubbed --install
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run tts_stubbed --check
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q -- "-fL --retry 3 -C - -o .*model.bin.part https://huggingface.co/org/preset-repo/resolve/rev1/model.bin" "$CURL_LOG" || { cat "$CURL_LOG"; return 1; }
  ! grep -q "clone-repo" "$CURL_LOG" || { cat "$CURL_LOG"; return 1; }
  grep -q "^venv --python 3.12 $LOCAL_MEDIA_HOME/venv$" "$UV_LOG" || { cat "$UV_LOG"; return 1; }
  grep -q "^pip install --python $LOCAL_MEDIA_HOME/venv/bin/python --require-hashes -r $TOOLS/requirements.txt$" "$UV_LOG" || { cat "$UV_LOG"; return 1; }
  : > "$CURL_LOG"; : > "$UV_LOG"
  run tts_stubbed --install
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -s "$CURL_LOG" ] || { cat "$CURL_LOG"; return 1; }
  [ ! -s "$UV_LOG" ]
}

@test "--install with bad bytes exits 1 and leaves no model file or .part" {
  CURL_BAD=1 run tts_stubbed --install
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"does not match the pin"* ]] || { echo "$output"; return 1; }
  [ -z "$(find "$LOCAL_MEDIA_HOME/models" -type f)" ] || { find "$LOCAL_MEDIA_HOME"; return 1; }
}

@test "a finished .part left by an interrupted run is used without fetching it again" {
  mkdir -p "$LOCAL_MEDIA_HOME/models/whisper"
  cp "$SERVE/org/whisper-repo/ggml-small.en.bin" "$LOCAL_MEDIA_HOME/models/whisper/ggml-small.en.bin.part"
  run tts_stubbed --install
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  ! grep -q "whisper-repo" "$CURL_LOG" || { cat "$CURL_LOG"; return 1; }
  [ -f "$LOCAL_MEDIA_HOME/models/whisper/ggml-small.en.bin" ]
}

@test "a failed uv install leaves --check at 3, and a changed lock does too" {
  UV_FAIL=1 run tts_stubbed --install
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
  run tts_stubbed --check
  [ "$status" -eq 3 ] || { echo "$output"; return 1; }
  [[ "$output" == *"venv: missing"* ]] || { echo "$output"; return 1; }
  run tts_stubbed --install
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  echo stale > "$LOCAL_MEDIA_HOME/venv/.requirements-sha256"
  run tts_stubbed --check
  [ "$status" -eq 3 ]
}

@test "--install names the brew command for each missing tool before downloading" {
  py="$(command -v python3)"
  mkdir -p "$T/bare"
  WHISPER_CLI= PATH="$T/bare" run "$py" -I "$TOOLS/local_tts.py" --install
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"brew install uv"* ]] || { echo "$output"; return 1; }
  cp "$STUB/uv" "$T/bare/uv"
  WHISPER_CLI= PATH="$T/bare" run "$py" -I "$TOOLS/local_tts.py" --install
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"brew install ffmpeg"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"brew install whisper-cpp"* ]] || { echo "$output"; return 1; }
  [ ! -e "$LOCAL_MEDIA_HOME" ]
}

@test "--install refuses when the disk cannot hold the download plus 1 GB" {
  python3 - <<'PY'
import json, os
p = os.environ["LOCAL_TTS_PINS"]
pins = json.load(open(p))
pins["venv_size"] = 10 ** 18
json.dump(pins, open(p, "w"))
PY
  run tts_stubbed --install
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"disk"* ]] || { echo "$output"; return 1; }
  [ ! -s "$CURL_LOG" ] && [ ! -s "$UV_LOG" ] || false
}

@test "--install --clone fetches the clone set and never the preset" {
  run tts_stubbed --install --clone
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q "clone-repo" "$CURL_LOG" || { cat "$CURL_LOG"; return 1; }
  ! grep -q "preset-repo" "$CURL_LOG" || { cat "$CURL_LOG"; return 1; }
  run tts_stubbed --check --clone
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "--check is 3 without whisper-cli, but not for a missing uv alone" {
  installed
  py="$(command -v python3)"
  mkdir -p "$T/bare"
  cp "$MEDIA_STUB/ffmpeg" "$MEDIA_STUB/ffprobe" "$T/bare/"
  PATH="$T/bare" run "$py" -I "$TOOLS/local_tts.py" --check
  [ "$status" -eq 0 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"uv: missing"* ]] || { echo "$output"; return 1; }
  WHISPER_CLI= PATH="$T/bare" run "$py" -I "$TOOLS/local_tts.py" --check
  [ "$status" -eq 3 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"whisper-cli: missing"* ]] || { echo "$output"; return 1; }
}

# --- generate ---------------------------------------------------------------

@test "an inherited Hugging Face cache does not reach the generator" {
  need_ffmpeg; installed
  echo "Hello there." > "$T/work/in.txt"
  HF_HUB_CACHE="$T/elsewhere" HUGGINGFACE_HUB_CACHE="$T/elsewhere2" run generate
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  python3 - "$T" <<'PY'
import json, sys
env = json.loads(open(sys.argv[1] + "/state/gen.log").readline())["env"]
assert env["HF_HUB_CACHE"] == sys.argv[1] + "/media home/hf/hub", env
assert env["HUGGINGFACE_HUB_CACHE"] is None, env
PY
}

@test "generate writes a 44.1 kHz mp3, words and reply, offline, with offset chunk times" {
  need_ffmpeg; installed
  python3 -c 'print(" ".join("Sentence %d has exactly ten words in it for this test." % i for i in range(8)))' > "$T/work/in.txt"
  run generate
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"heard "*" of "*" words"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *" words a second -> $T/work/words.json"* ]] || { echo "$output"; return 1; }
  [ "$(ffprobe -v error -show_entries stream=sample_rate -of csv=p=0 "$T/work/voice.mp3")" = 44100 ] || false
  python3 - "$T" <<'PY'
import json, sys
t = sys.argv[1]
script = open(t + "/work/in.txt").read().split()
words = json.load(open(t + "/work/words.json"))
runs = [json.loads(line) for line in open(t + "/state/gen.log")]
assert [w[0] for w in words] == script
assert len(runs) == 2 and all(len(r["text"].split()) <= 60 for r in runs), runs
assert runs[0]["text"].endswith(".") and " ".join(r["text"] for r in runs) == " ".join(script)
flat = [x for w in words for x in w[1:]]
assert flat == sorted(flat), flat
first = len(runs[0]["text"].split())
assert abs(words[first][1] - first * 0.1) < 0.02, words[first]
assert abs(words[-1][2] - len(script) * 0.1) < 0.02, words[-1]
r = runs[0]
assert r["argv"][r["argv"].index("--voice") + 1] == "ryan"
assert r["argv"][r["argv"].index("--lang_code") + 1] == "English" and "--join_audio" in r["argv"]
assert r["argv"][r["argv"].index("--model") + 1].endswith("/models/qwen3-tts-preset")
assert r["env"] == {"HF_HUB_OFFLINE": "1", "HF_HUB_DISABLE_TELEMETRY": "1", "HF_HOME": t + "/media home/hf",
                    "HF_HUB_CACHE": t + "/media home/hf/hub", "HUGGINGFACE_HUB_CACHE": None}, r["env"]
al = json.load(open(t + "/work/words.reply.json"))["alignment"]
assert "".join(al["characters"]) == " ".join(script)
PY
}

@test "a sentence over 60 words splits at commas, then at words" {
  need_ffmpeg; installed
  python3 -c 'print("a " * 39 + "b, " + "c " * 39 + "d, " + "e " * 129 + "f.")' > "$T/work/in.txt"
  run generate
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  python3 - "$T" <<'PY'
import json, sys
texts = [json.loads(line)["text"] for line in open(sys.argv[1] + "/state/gen.log")]
assert [len(t.split()) for t in texts] == [40, 40, 60, 60, 10], [len(t.split()) for t in texts]
assert texts[0].endswith("b,") and texts[1].endswith("d,")
PY
}

@test "clone passes the reference audio and transcript instead of a voice" {
  need_ffmpeg; installed
  echo "Hello there." > "$T/work/in.txt"
  : > "$T/work/my ref.wav"
  echo "- what the reference says" > "$T/work/ref.txt"
  run bash -c "cd '$T/work' && python3 -I '$TOOLS/local_tts.py' --text-file in.txt --out voice.mp3 --words words.json --ref-audio 'my ref.wav' --ref-text ref.txt"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  python3 - "$T" <<'PY'
import json, sys
argv = json.loads(open(sys.argv[1] + "/state/gen.log").readline())["argv"]
ref = argv[argv.index("--ref_audio") + 1]
assert ref.startswith("/") and ref.endswith("/my ref.wav"), ref
assert "--ref_text=- what the reference says" in argv and "--voice" not in argv, argv
assert argv[argv.index("--model") + 1].endswith("/models/qwen3-tts-clone")
PY
}

@test "shell syntax and spaces in names are passed through, never run" {
  need_ffmpeg; installed
  mkdir -p "$T/work/a dir"
  printf '%s' 'Say $(touch pwned) and `touch pwned2` now.' > "$T/work/a dir/my script.txt"
  # Whisper writes what it hears, without the brackets.
  export WHISPER_HEARD="Say touch pwned and touch pwned2 now."
  run bash -c "cd '$T/work' && python3 -I '$TOOLS/local_tts.py' --text-file 'a dir/my script.txt' --out 'a dir/-my voice.mp3' --words 'a dir/my words.json'"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -z "$(find "$T" -name 'pwned*')" ] || { find "$T" -name 'pwned*'; return 1; }
  [ "$(cat "$STATE/chunk0.txt")" = 'Say $(touch pwned) and `touch pwned2` now.' ] || { cat "$STATE/chunk0.txt"; return 1; }
  [ "$(ls "$T/work/a dir" | tr '\n' '|')" = "-my voice.mp3|my script.txt|my words.json|my words.reply.json|" ] || { ls "$T/work/a dir"; return 1; }
}

@test "a failing generator or whisper exits 1 and leaves existing outputs alone" {
  need_ffmpeg; installed
  echo "Hello there." > "$T/work/in.txt"
  echo old-mp3 > "$T/work/voice.mp3"
  GEN_MODE=nowav run generate
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"Error loading model: boom"* ]] || { echo "$output"; return 1; }
  WHISPER_FAIL=1 run generate
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"failed to load model"* ]] || { echo "$output"; return 1; }
  [ "$(cat "$T/work/voice.mp3")" = old-mp3 ] || false
  [ "$(ls "$T/work" | tr '\n' ' ')" = "in.txt voice.mp3 " ]
}

@test "a bad take exits 1 and keeps the files" {
  need_ffmpeg; installed
  echo "One two three four five." > "$T/work/in.txt"
  WHISPER_HEARD="one two banana" run generate
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"heard 2 of 5 words"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"run it again"* ]] || { echo "$output"; return 1; }
  [ -s "$T/work/voice.mp3" ] && [ -s "$T/work/words.json" ] && [ -s "$T/work/words.reply.json" ] || false
}

@test "generate when not installed exits 3 with the install command and its size" {
  echo "Hello there." > "$T/work/in.txt"
  run tts_stubbed --text-file "$T/work/in.txt" --out "$T/work/v.mp3" --words "$T/work/w.json"
  [ "$status" -eq 3 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"local_tts.py --install"* && "$output" == *"0.50 GB"* ]] || { echo "$output"; return 1; }
  [[ "$output" != *"--clone"* ]] || { echo "$output"; return 1; }
  : > "$T/work/r.wav"
  run tts_stubbed --text-file "$T/work/in.txt" --out "$T/work/v.mp3" --words "$T/work/w.json" --ref-audio "$T/work/r.wav" --ref-text "$T/work/in.txt"
  [ "$status" -eq 3 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"--install --clone"* ]] || { echo "$output"; return 1; }
}

@test "a machine that is not an Apple Silicon Mac exits 5 in every mode" {
  export LOCAL_TTS_PLATFORM=Linux-x86_64
  for mode in --check --install "--text-file x --out y --words z" --nonsense; do
    run tts $mode
    [ "$status" -eq 5 ] || { echo "$mode: $status $output"; return 1; }
    [[ "$output" == *"Apple Silicon Mac"* ]] || { echo "$output"; return 1; }
  done
}

@test "bad usage exits 2 and says what is wrong" {
  installed
  echo "Hello." > "$T/work/in.txt"; printf '  \n' > "$T/work/empty.txt"; : > "$T/work/r.wav"
  base="--out $T/work/v.mp3 --words $T/work/w.json"
  in="--text-file $T/work/in.txt"
  # "expected message|arguments"
  for case in \
    "one of the arguments --check|" \
    "needs --out and --words|$in" \
    "go together|$in $base --ref-audio $T/work/r.wav" \
    "go together|$in $base --ref-text $T/work/in.txt" \
    "cannot be used with a reference|$in $base --voice ryan --ref-audio $T/work/r.wav --ref-text $T/work/in.txt" \
    "must be one of|$in $base --voice bob" \
    "no text in|--text-file $T/work/empty.txt $base" \
    "not allowed with|--check --install"; do
    run tts_stubbed ${case#*|}
    [ "$status" -eq 2 ] || { echo "[$case] $status $output"; return 1; }
    [[ "$output" == *"${case%%|*}"* ]] || { echo "[$case] $output"; return 1; }
  done
}

@test "--out, --words and the reply file must be three different paths" {
  installed
  echo "Hello." > "$T/work/in.txt"
  cd "$T/work"
  # "out|words": the same file twice (also spelt two ways), then out on the reply.
  for case in "a.json|a.json" "a.json|$T/work/a.json" "w.reply.json|w.json" "w.reply.json|w"; do
    run tts_stubbed --text-file in.txt --out "${case%|*}" --words "${case#*|}"
    [ "$status" -eq 2 ] || { echo "[$case] $status $output"; return 1; }
    [[ "$output" == *"must be different files"* ]] || { echo "[$case] $output"; return 1; }
    [ "$(ls)" = in.txt ] || { ls; return 1; }
  done
}

@test "an output that is a directory, missing audio and unreadable input exit 2" {
  installed
  w="$T/work"
  echo "Hello." > "$w/in.txt"; : > "$w/r.wav"; printf '\377\376\375' > "$w/bad.txt"
  mkdir "$w/d" "$w/e.reply.json"
  ok="--out $w/v.mp3 --words $w/w.json"
  for case in \
    "is a directory|--text-file $w/in.txt --out $w/d --words $w/w.json" \
    "is a directory|--text-file $w/in.txt --out $w/v.mp3 --words $w/d" \
    "is a directory|--text-file $w/in.txt --out $w/v.mp3 --words $w/e.json" \
    "no such reference audio|--text-file $w/in.txt $ok --ref-audio $w/none.wav --ref-text $w/in.txt" \
    "cannot read|--text-file $w/none.txt $ok" \
    "cannot read|--text-file $w/bad.txt $ok" \
    "cannot read|--text-file $w/in.txt $ok --ref-audio $w/r.wav --ref-text $w/none.txt"; do
    run tts_stubbed ${case#*|}
    [ "$status" -eq 2 ] || { echo "[$case] $status $output"; return 1; }
    [[ "$output" == *"${case%%|*}"* ]] || { echo "[$case] $output"; return 1; }
  done
}

@test "a take with exactly 80 percent of the words passes, one below fails" {
  need_ffmpeg; installed
  echo "One two three four five." > "$T/work/in.txt"
  WHISPER_HEARD="one two three four banana" run generate
  [ "$status" -eq 0 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"heard 4 of 5 words"* ]] || { echo "$output"; return 1; }
  WHISPER_HEARD="one two three banana banana" run generate
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"heard 3 of 5 words"* ]] || { echo "$output"; return 1; }
}

@test "an output that is one of the inputs exits 2 and leaves the input alone" {
  installed
  cd "$T/work"
  echo "Hello there." > s.txt; echo "Hi." > ref.txt; echo "not really audio" > me.mp3
  ln s.txt hard.json; ln -s me.mp3 soft.mp3
  before="$(cat s.txt ref.txt me.mp3; ls)"
  clone="--ref-audio me.mp3 --ref-text ref.txt"
  for case in \
    "--out v.mp3 --words s.txt" \
    "--out me.mp3 --words w.json $clone" \
    "--out v.mp3 --words ref.txt $clone" \
    "--out v.mp3 --words hard.json" \
    "--out soft.mp3 --words w.json $clone" \
    "--out S.TXT --words w.json"; do
    run generate_from s.txt $case
    [ "$status" -eq 2 ] || { echo "[$case] $status $output"; return 1; }
    [[ "$output" == *"is also an input"* ]] || { echo "[$case] $output"; return 1; }
    [ "$(cat s.txt ref.txt me.mp3; ls)" = "$before" ] || { echo "[$case]"; ls; return 1; }
  done
}

@test "outputs that differ only in case are the same file" {
  installed
  echo "Hello." > "$T/work/in.txt"
  cd "$T/work"
  run tts_stubbed --text-file in.txt --out A.json --words a.json
  [ "$status" -eq 2 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"must be different files"* ]] || { echo "$output"; return 1; }
  [ "$(ls)" = in.txt ]
}

@test "an output inside another output's path exits 2 before any generation" {
  installed
  echo "Hello there." > "$T/work/in.txt"
  cd "$T/work"
  for case in "x|x/w.json" "w.json/v.mp3|w.json" "w.reply.json/v.mp3|w.json" "X|x/new/w.json"; do
    run generate_from in.txt --out "${case%|*}" --words "${case#*|}"
    [ "$status" -eq 2 ] || { echo "[$case] $status $output"; return 1; }
    [[ "$output" == *"must be different files"* ]] || { echo "[$case] $output"; return 1; }
    [ ! -e "$STATE/gen.log" ] && [ "$(ls)" = in.txt ] || { ls; return 1; }
  done
}

@test "outputs that differ only in how an accent is stored are the same file" {
  installed
  echo "Hello." > "$T/work/in.txt"
  cd "$T/work"
  run generate_from in.txt --out "$(printf 'caf\303\251.json')" --words "$(printf 'cafe\314\201.json')"
  [ "$status" -eq 2 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"must be different files"* ]] || { echo "$output"; return 1; }
  [ "$(ls)" = in.txt ]
}

@test "an output folder that is a broken link exits 2 before any generation" {
  installed
  echo "Hello there." > "$T/work/in.txt"
  cd "$T/work"
  ln -s "$T/gone" broken
  for case in "--out broken/v.mp3 --words w.json" "--out v.mp3 --words broken/new/w.json"; do
    run generate_from in.txt $case
    [ "$status" -eq 2 ] || { echo "[$case] $status $output"; return 1; }
    [[ "$output" == *"cannot write to "*"/work/broken"* ]] || { echo "[$case] $output"; return 1; }
    [ ! -e "$STATE/gen.log" ] || return 1
  done
}

@test "--install on a complete install that is read-only ends ready" {
  [ "$(id -u)" -ne 0 ] || skip "root can write anywhere"
  run tts_stubbed --install
  [ "$status" -eq 0 ]
  chmod -R a-w "$LOCAL_MEDIA_HOME"
  run tts_stubbed --install
  chmod -R u+w "$LOCAL_MEDIA_HOME"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"ready: "* ]] || return 1
}

@test "--install with a broken link below the install folder stops before installing anything" {
  local link
  for link in models models/qwen3-tts-preset; do
    rm -rf "$LOCAL_MEDIA_HOME"
    mkdir -p "$(dirname "$LOCAL_MEDIA_HOME/$link")"
    ln -s "$T/gone" "$LOCAL_MEDIA_HOME/$link"
    run tts_stubbed --install
    [ "$status" -eq 1 ] || { echo "$link: $status $output"; return 1; }
    [[ "$output" == *"cannot write to "*"/$link" ]] || { echo "$link: $output"; return 1; }
    [ ! -e "$UV_LOG" ] && [ ! -e "$CURL_LOG" ] || { echo "$link: something was installed"; return 1; }
  done
}

@test "--install into a broken link stops with a plain message and downloads nothing" {
  ln -s "$T/gone" "$LOCAL_MEDIA_HOME"
  run tts_stubbed --install
  [ "$status" -eq 1 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"cannot write to $LOCAL_MEDIA_HOME"* ]] || { echo "$output"; return 1; }
  [ ! -e "$CURL_LOG" ] && [ ! -e "$UV_LOG" ] && [ ! -e "$T/gone" ] || return 1
}

@test "an output under a file exits 2 before any generation" {
  installed
  echo "Hello there." > "$T/work/in.txt"
  cd "$T/work"
  for case in "--out in.txt/v.mp3 --words w.json" "--out v.mp3 --words in.txt/new/w.json"; do
    run generate_from in.txt $case
    [ "$status" -eq 2 ] || { echo "[$case] $status $output"; return 1; }
    [[ "$output" == *"cannot write to"* ]] || { echo "[$case] $output"; return 1; }
    [ ! -e "$STATE/gen.log" ] && [ "$(ls)" = in.txt ] || { ls; return 1; }
  done
}

@test "an output in an unwritable folder exits 2 before any generation" {
  [ "$(id -u)" -ne 0 ] || skip "root can write anywhere"
  installed
  echo "Hello there." > "$T/work/in.txt"
  mkdir "$T/work/locked"; chmod 500 "$T/work/locked"
  cd "$T/work"
  run generate_from in.txt --out v.mp3 --words locked/new/w.json
  chmod 700 locked
  [ "$status" -eq 2 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"cannot write to"* ]] || { echo "$output"; return 1; }
  [ ! -e "$STATE/gen.log" ] && [ ! -e v.mp3 ] && [ -z "$(ls locked)" ] || false
}

# --- the skill ---------------------------------------------------------------

SKILL_REL=marketing-skills/content/video-editing/skills/local-tts
# The body only: the frontmatter is what a tool reads to pick the skill.
skill_body() { awk '/^---$/ { n++; next } n >= 2' "$REPO_ROOT/$SKILL_REL/SKILL.md"; }

@test "every flag SKILL.md gives the tool exists in --help" {
  help="$(tts --help)"
  # --from-response belongs to vo-words.py, not to this tool.
  flags="$(skill_body | grep -oE -- '--[a-z][a-z-]*' | sort -u | grep -vx -- '--from-response')"
  [ -n "$flags" ] || false
  for flag in $flags; do
    grep -qE -- "(^|[^a-z-])$flag([^a-z-]|$)" <<<"$help" || { echo "no such flag: $flag"; return 1; }
  done
}

@test "the preset voices SKILL.md lists are the tool's" {
  listed="$(skill_body | grep '^Preset voices:' | grep -oE '`[a-z_]+`' | tr -d '`' | sort | tr '\n' ' ')"
  actual="$(python3 -B -c "import sys; sys.path.insert(0, '$TOOLS'); import local_tts
print('\\n'.join(local_tts.VOICES))" | sort | tr '\n' ' ')"
  [ "$listed" = "$actual" ] || { echo "listed: $listed"; echo "tool: $actual"; return 1; }
}

@test "the skill works through a symlinked install" {
  . "$REPO_ROOT/scripts/lib/skills-lib.sh"
  link_skill_into "$T/skills" "$REPO_ROOT/$SKILL_REL/SKILL.md"
  [ -L "$T/skills/local-tts/tools" ] || { ls -l "$T/skills/local-tts"; return 1; }
  unset LOCAL_TTS_PINS # the real pins, found through the link
  PATH="$MEDIA_STUB:$PATH" run python3 -I "$T/skills/local-tts/tools/local_tts.py" --check
  [ "$status" -eq 3 ] || { echo "$status $output"; return 1; }
  [[ "$output" == *"qwen3-tts-preset: missing"* ]] || { echo "$output"; return 1; }
  [ ! -e "$LOCAL_MEDIA_HOME" ]
}

# The command SKILL.md gives for finding the paid key, with its placeholders filled.
key_check() {
  skill_body | awk '/^```bash$/ { block = ""; on = 1; next }
    /^```$/ { if (on && block ~ /printenv/) printf "%s", block; on = 0; next }
    on { block = block $0 "\n" }' |
    sed -e "s|<key-name>|PAID_KEY|" -e "s|<calling-skill-dir>|$T/calling skill|"
}

@test "the key check in SKILL.md says where the key is set and never prints it" {
  cmd="$(key_check)"
  [ -n "$cmd" ] || false
  mkdir -p "$T/calling skill" "$T/checkout skill" "$T/project"
  : > "$T/checkout skill/SKILL.md"
  real="$(cd -P "$T/checkout skill" && pwd)/.env"
  cd "$T/project"
  unset PAID_KEY
  for shell in bash zsh; do
    command -v "$shell" >/dev/null || continue
    printf '# PAID_KEY=hidden\nPAID_KEY=\nPAID_KEY=""\nOTHER_PAID_KEY=x\n' > .env
    rm -f "$T/calling skill/.env"
    run "$shell" -c "$cmd"
    [ "$status" -eq 0 ] && [ -z "$output" ] || { echo "$shell unset: $status $output"; return 1; }
    echo 'PAID_KEY="s3cret"' > "$T/calling skill/.env"
    run "$shell" -c "$cmd"
    [ "$output" = "$T/calling skill/.env" ] || { echo "$shell skill: $output"; return 1; }
    echo ' PAID_KEY = s3cret' > .env
    PAID_KEY=s3cret run "$shell" -c "$cmd"
    [ "$output" = "$T/calling skill/.env"$'\n'"./.env"$'\n'"set in the environment" ] || { echo "$shell all: $output"; return 1; }
    # A ./setup install: a real folder of links, and no link for .env.
    rm "$T/calling skill/.env" .env
    ln -s "$T/checkout skill/SKILL.md" "$T/calling skill/SKILL.md"
    echo 'PAID_KEY=s3cret' > "$T/checkout skill/.env"
    run "$shell" -c "$cmd"
    [ "$status" -eq 0 ] && [ "$output" = "$real" ] || { echo "$shell linked: $status $output"; return 1; }
    # The skill's folder written with a tilde, both linked and holding its own .env.
    tilde="$(sed "s|$T/calling skill|~/calling skill|g" <<<"$cmd")"
    HOME="$T" run "$shell" -c "$tilde"
    [ "$status" -eq 0 ] && [ "$output" = "$real" ] || { echo "$shell tilde link: $status $output"; return 1; }
    echo 'PAID_KEY=s3cret' > "$T/calling skill/.env"
    HOME="$T" run "$shell" -c "$tilde"
    [ "$output" = "$T/calling skill/.env"$'\n'"$real" ] || { echo "$shell tilde: $output"; return 1; }
    rm "$T/calling skill/.env"
    # No calling skill: the placeholder stays unfilled.
    echo 'PAID_KEY=s3cret' > .env
    run "$shell" -c "$(sed "s|$T/calling skill|<calling-skill-dir>|g" <<<"$cmd")"
    [ "$status" -eq 0 ] && [ "$output" = ./.env ] || { echo "$shell no caller: $status $output"; return 1; }
    rm "$T/calling skill/SKILL.md" "$T/checkout skill/.env"
  done
}
