"""Free local voiceover on an Apple Silicon Mac, for when there is no ElevenLabs key.

Run as: python3 -I local_tts.py --check | --install | --text-file ... (see --help)
Exit codes: 0 ok, 1 failed, 2 bad usage, 3 not installed, 5 this machine cannot.
"""
import argparse
import hashlib
import itertools
import json
import os
import platform
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import unicodedata
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)  # -I leaves the script's directory off the path
sys.dont_write_bytecode = True
import align  # noqa: E402

OK, FAILED, USAGE, NOT_INSTALLED, UNSUPPORTED = 0, 1, 2, 3, 5
VOICES = "serena vivian uncle_fu ryan aiden ono_anna sohee eric dylan".split()
REQUIREMENTS = os.path.join(HERE, "requirements.txt")
MARKER = ".requirements-sha256"
GENERATOR = "mlx_audio.tts.generate"
CHUNK_WORDS = 60
GOOD_TAKE = 0.80
BREW = {"uv": "uv", "ffmpeg": "ffmpeg", "ffprobe": "ffmpeg", "whisper-cli": "whisper-cpp"}


class Stop(Exception):
    def __init__(self, code, message):
        super().__init__(message)
        self.code = code


def root():
    return os.path.abspath(os.environ.get("LOCAL_MEDIA_HOME")
                           or os.path.expanduser("~/.superskills/local-media"))


def load_pins():
    with open(os.environ.get("LOCAL_TTS_PINS") or os.path.join(HERE, "pins.json")) as f:
        return json.load(f)


def model_names(clone):
    return ["clone" if clone else "preset", "whisper"]


def command(name):
    """Full path of an external command, or None."""
    override = os.environ.get("WHISPER_CLI") if name == "whisper-cli" else None
    found = shutil.which(override or name)
    return os.path.abspath(found) if found else None


def brew_hint(names):
    missing = dict.fromkeys(BREW[n] for n in names if not command(n))
    return "\n".join("missing command, run: brew install " + package for package in missing)


def sha256(path):
    digest = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1 << 20), b""):
            digest.update(block)
    return digest.hexdigest()


def nearest_existing(path):
    """The path itself, or its closest ancestor that exists. A broken link counts:
    nothing can be created through it."""
    while not os.path.lexists(path):
        path = os.path.dirname(path)
    return path


def writable_folder(path):
    """The folder that path would be created in, or None when nothing can be."""
    folder = nearest_existing(path)
    return folder if os.path.isdir(folder) and os.access(folder, os.W_OK | os.X_OK) else None


def spelling(path):
    """One form per file name: links resolved, case and accent encoding ignored."""
    plain = unicodedata.normalize("NFD", os.path.realpath(path)).casefold()
    return unicodedata.normalize("NFD", plain)


def same_file(a, b):
    """True for one file spelt two ways: links, letter case, accents or a hard link."""
    if spelling(a) == spelling(b):
        return True
    return os.path.exists(a) and os.path.exists(b) and os.path.samefile(a, b)


def collide(a, b):
    """True when a and b are one file, or one would have to be a folder holding the other."""
    x, y = spelling(a), spelling(b)
    return same_file(a, b) or x.startswith(y + os.sep) or y.startswith(x + os.sep)


def file_state(path, entry, hashed):
    if not os.path.isfile(path):
        return "missing"
    if os.path.getsize(path) != entry["size"] or (hashed and sha256(path) != entry["sha256"]):
        return "bad hash"
    return "ok"


def model_files(pins, name, hashed):
    """[(destination, pin, url, state)] for one model."""
    model = pins["models"][name]
    out = []
    for entry in model["files"]:
        path = os.path.join(root(), "models", model["dir"], entry["path"])
        url = "https://huggingface.co/%s/resolve/%s/%s" % (model["repo"], model["revision"], entry["path"])
        out.append((path, entry, url, file_state(path, entry, hashed)))
    return out


def venv_dir():
    return os.path.join(root(), "venv")


def venv_ready():
    if os.environ.get("LOCAL_TTS_GENERATE"):
        return True
    try:
        with open(os.path.join(venv_dir(), MARKER)) as f:
            installed = f.read().strip()
    except OSError:
        return False
    return installed == sha256(REQUIREMENTS) and os.path.isfile(os.path.join(venv_dir(), "bin", GENERATOR))


def survey(pins, clone, hashed):
    """(venv ok, {model name: model_files()}, bytes still to download)."""
    venv = venv_ready()
    models = {name: model_files(pins, name, hashed) for name in model_names(clone)}
    needed = 0 if venv else pins["venv_size"]
    needed += sum(entry["size"] for files in models.values()
                  for _, entry, _, state in files if state != "ok")
    return venv, models, needed


def gigabytes(size):
    return "%.2f GB" % (size / 1e9)


def check(pins, clone):
    for name in BREW:
        print("%s: %s" % (name, "ok" if command(name) else "missing"))
    venv, models, needed = survey(pins, clone, hashed=True)
    print("venv: " + ("ok" if venv else "missing"))
    ready = venv and not brew_hint(["ffmpeg", "ffprobe", "whisper-cli"])
    for name, files in models.items():
        states = {state for _, _, _, state in files}
        state = next((s for s in ("bad hash", "missing") if s in states), "ok")
        print("%s: %s" % (pins["models"][name]["dir"], state))
        ready = ready and state == "ok"
    print("to download: " + gigabytes(needed))
    return OK if ready else NOT_INSTALLED


def run(argv, **kwargs):
    if subprocess.run(argv, **kwargs).returncode != 0:
        raise Stop(FAILED, "failed: " + " ".join(shlex.quote(a) for a in argv))


def install_venv(pins):
    venv = venv_dir()
    if os.path.islink(venv):
        os.unlink(venv)
    elif os.path.exists(venv):
        shutil.rmtree(venv)  # half-made or built from an older lock
    uv = command("uv")
    run([uv, "venv", "--python", pins["python"], venv])
    run([uv, "pip", "install", "--python", os.path.join(venv, "bin", "python"),
         "--require-hashes", "-r", REQUIREMENTS])
    with open(os.path.join(venv, MARKER), "w") as f:
        f.write(sha256(REQUIREMENTS) + "\n")


def fetch(path, entry, url):
    part = path + ".part"
    os.makedirs(os.path.dirname(path), exist_ok=True)
    # A full-size .part has nothing left to resume: the server would refuse it.
    if not (os.path.isfile(part) and os.path.getsize(part) >= entry["size"]):
        print("downloading %s (%s)" % (url, gigabytes(entry["size"])), flush=True)
        run(["curl", "-fL", "--retry", "3", "-C", "-", "-o", part, url])
    if file_state(part, entry, hashed=True) != "ok":
        if os.path.exists(part):
            os.remove(part)
        raise Stop(FAILED, "size or sha256 of %s does not match the pin; removed it" % url)
    os.replace(part, path)


def install(pins, clone):
    hint = brew_hint(BREW)
    if hint:
        raise Stop(FAILED, hint)
    venv, models, needed = survey(pins, clone, hashed=True)
    folders = [] if venv else [root()]
    folders += [os.path.dirname(path) for files in models.values()
                for path, _, _, state in files if state != "ok"]
    for folder in folders:
        if not writable_folder(folder):
            raise Stop(FAILED, "cannot write to " + nearest_existing(folder))
    free = shutil.disk_usage(nearest_existing(root())).free
    if needed and free < needed + 10 ** 9:
        raise Stop(FAILED, "not enough disk space: need %s plus 1 GB spare, %s free"
                   % (gigabytes(needed), gigabytes(free)))
    if not venv:
        install_venv(pins)
    for files in models.values():
        for path, entry, url, state in files:
            if state != "ok":
                fetch(path, entry, url)
    print("ready: " + root())
    return OK


def chunks(text):
    """Split at sentence ends into pieces of at most CHUNK_WORDS words."""
    units = []
    for sentence in re.split(r"(?<=[.!?\u2026])\s+|(?<=[.!?\u2026][\"')\]\u201d\u2019])\s+", text):
        words = sentence.split()
        pieces = [sentence] if len(words) <= CHUNK_WORDS else re.split(r"(?<=[,;:])\s+", sentence)
        for piece in pieces:
            words = piece.split()
            units.extend(words[i:i + CHUNK_WORDS] for i in range(0, len(words), CHUNK_WORDS))
    packed = []
    for unit in units:
        if packed and len(packed[-1]) + len(unit) <= CHUNK_WORDS:
            packed[-1] = packed[-1] + unit
        else:
            packed.append(unit)
    return [" ".join(words) for words in packed]


def tool(argv, env=None):
    """Run a media tool quietly; return (exit status, last lines of its output)."""
    done = subprocess.run(argv, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, universal_newlines=True, errors="replace")
    return done.returncode, "\n".join(done.stdout.strip().splitlines()[-15:])


def must(argv, expect, env=None):
    """Run argv; it must exit 0 and leave the file `expect` behind."""
    status, tail = tool(argv, env)
    if status != 0 or not os.path.isfile(expect):
        raise Stop(FAILED, "%s wrote no %s (exit %d):\n%s"
                   % (os.path.basename(argv[0]), os.path.basename(expect), status, tail))


def speak(text, voice_args, model_dir, whisper_model, work):
    """Generate and time every chunk; return (chunk wavs, words, matched)."""
    override = os.environ.get("LOCAL_TTS_GENERATE")
    generator = os.path.abspath(override) if override else os.path.join(venv_dir(), "bin", GENERATOR)
    env = dict(os.environ, HF_HUB_OFFLINE="1", HF_HUB_DISABLE_TELEMETRY="1",
               HF_HOME=os.path.join(root(), "hf"), HF_HUB_CACHE=os.path.join(root(), "hf", "hub"))
    env.pop("HUGGINGFACE_HUB_CACHE", None)  # the old name, which would point outside root
    wavs, words, matched, offset = [], [], 0, 0.0
    for index, chunk in enumerate(chunks(text)):
        prefix = "chunk%d" % index
        base = os.path.join(work, prefix)
        wav, small = base + ".wav", base + ".16k.wav"
        must([generator, "--model", model_dir] + voice_args +
             ["--lang_code", "English", "--text=" + chunk, "--output_path", work,
              "--file_prefix", prefix, "--join_audio"], wav, env)
        must([command("ffmpeg"), "-nostdin", "-v", "error", "-y", "-i", wav,
              "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", small], small)
        must([command("whisper-cli"), "-m", whisper_model, "-f", small,
              "-ml", "1", "-sow", "-ojf", "-of", base], base + ".json")
        # Word splitting can cut a multi-byte character in two.
        with open(base + ".json", encoding="utf-8", errors="replace") as f:
            heard = align.whisper_words(json.load(f))
        with wave.open(small) as audio:
            seconds = audio.getnframes() / float(audio.getframerate())
        timed, hits = align.align(chunk, heard)
        words.extend([w, round(offset + min(a, seconds), 3), round(offset + min(b, seconds), 3)]
                     for w, a, b in timed)
        matched += hits
        offset += seconds
        wavs.append(wav)
    return wavs, words, matched


def publish(outputs):
    """Copy every (source, destination) beside its destination, then rename all."""
    staged = []
    try:
        for source, destination in outputs:
            os.makedirs(os.path.dirname(destination), exist_ok=True)
            temp = "%s.tmp%d" % (destination, os.getpid())
            staged.append((temp, destination))
            shutil.copyfile(source, temp)
        for temp, destination in staged:
            os.replace(temp, destination)
    finally:
        for temp, _ in staged:
            if os.path.exists(temp):
                os.remove(temp)


def read_text(path):
    """The file's text with whitespace collapsed; empty or unreadable is bad usage."""
    try:
        with open(path, encoding="utf-8-sig") as f:
            text = " ".join(f.read().split())
    except (OSError, UnicodeError) as error:
        raise Stop(USAGE, "cannot read %s: %s" % (path, error))
    if not text:
        raise Stop(USAGE, "no text in " + path)
    return text


def generate(pins, args):
    clone = args.ref_audio is not None
    if clone != (args.ref_text is not None):
        raise Stop(USAGE, "--ref-audio and --ref-text go together")
    if clone and args.voice:
        raise Stop(USAGE, "--voice cannot be used with a reference")
    if args.voice and args.voice not in VOICES:
        raise Stop(USAGE, "--voice must be one of: " + " ".join(VOICES))
    if not (args.out and args.words):
        raise Stop(USAGE, "--text-file needs --out and --words")
    out, words_path = os.path.abspath(args.out), os.path.abspath(args.words)
    stem = words_path[:-len(".json")] if words_path.endswith(".json") else words_path
    reply_path = stem + ".reply.json"
    outputs = (out, words_path, reply_path)
    if any(collide(a, b) for a, b in itertools.combinations(outputs, 2)):
        raise Stop(USAGE, "--out, --words and %s must be different files, none inside another" % reply_path)
    inputs = [os.path.abspath(p) for p in (args.text_file, args.ref_audio, args.ref_text) if p]
    for path in outputs:
        if any(same_file(path, source) for source in inputs):
            raise Stop(USAGE, path + " is also an input; it would be overwritten")
        if os.path.isdir(path):
            raise Stop(USAGE, path + " is a directory")
        if not writable_folder(os.path.dirname(path)):
            raise Stop(USAGE, "cannot write to " + nearest_existing(os.path.dirname(path)))
    text = read_text(args.text_file)
    if clone:
        ref_audio = os.path.abspath(args.ref_audio)
        if not os.path.isfile(ref_audio):
            raise Stop(USAGE, "no such reference audio: " + ref_audio)
        voice_args = ["--ref_audio", ref_audio, "--ref_text=" + read_text(args.ref_text)]
    else:
        voice_args = ["--voice", args.voice or "ryan"]

    # Sizes only here: hashing gigabytes on every run is too slow.
    venv, models, needed = survey(pins, clone, hashed=False)
    hint = brew_hint(["ffmpeg", "ffprobe", "whisper-cli"])
    if hint or not venv or any(state != "ok" for files in models.values() for *_, state in files):
        again = ["python3", "-I", os.path.abspath(__file__), "--install"] + (["--clone"] if clone else [])
        raise Stop(NOT_INSTALLED, "local speech is not installed (%s to download). Run:\n  %s%s"
                   % (gigabytes(needed), " ".join(shlex.quote(a) for a in again),
                      "\n" + hint if hint else ""))

    model_dir = os.path.join(root(), "models", pins["models"][model_names(clone)[0]]["dir"])
    whisper_model = models["whisper"][0][0]
    with tempfile.TemporaryDirectory() as work:
        wavs, words, matched = speak(text, voice_args, model_dir, whisper_model, work)
        listing = os.path.join(work, "chunks.txt")
        with open(listing, "w") as f:
            f.writelines("file '%s'\n" % os.path.basename(w) for w in wavs)
        mp3 = os.path.join(work, "voice.mp3")
        must([command("ffmpeg"), "-nostdin", "-v", "error", "-y", "-f", "concat", "-safe", "0",
              "-i", listing, "-ar", "44100", "-b:a", "128k", "-f", "mp3", mp3], mp3)
        results = [(mp3, out)]
        for name, data, path in (("words.json", words, words_path),
                                 ("reply.json", align.reply(words), reply_path)):
            source = os.path.join(work, name)
            with open(source, "w", encoding="utf-8") as f:
                json.dump(data, f, ensure_ascii=False)
            results.append((source, path))
        publish(results)

    total, end = len(words), words[-1][2]
    print("heard %d of %d words" % (matched, total))
    print("%d words, %s s, %.1f words a second -> %s" % (total, end, total / end if end else 0, words_path))
    if matched < GOOD_TAKE * total:
        raise Stop(FAILED, "bad take: too few words came through. The files are kept; run it again.")
    return OK


def parse(argv):
    parser = argparse.ArgumentParser(prog="local_tts.py", description=__doc__.splitlines()[0])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true", help="report what is installed; changes nothing")
    mode.add_argument("--install", action="store_true", help="download only what is missing")
    mode.add_argument("--text-file", help="UTF-8 file with the script to speak")
    parser.add_argument("--clone", action="store_true", help="with --check/--install: the voice-clone set")
    parser.add_argument("--out", help="mp3 to write")
    parser.add_argument("--words", help="word timings JSON to write")
    parser.add_argument("--voice", help="preset voice (default ryan): " + " ".join(VOICES))
    parser.add_argument("--ref-audio", help="clip of the voice to clone")
    parser.add_argument("--ref-text", help="file holding the clip's transcript")
    return parser.parse_args(argv)


def main(argv):
    here = os.environ.get("LOCAL_TTS_PLATFORM") or "%s-%s" % (platform.system(), platform.machine())
    if here != "Darwin-arm64":
        print("Local speech needs an Apple Silicon Mac (this is %s)." % here, file=sys.stderr)
        return UNSUPPORTED
    args = parse(argv)
    try:
        pins = load_pins()
        if args.check:
            return check(pins, args.clone)
        if args.install:
            return install(pins, args.clone)
        return generate(pins, args)
    except Stop as stop:
        sys.stdout.flush()
        print(stop, file=sys.stderr)
        return stop.code
    except (OSError, ValueError, KeyError, wave.Error) as error:
        print("failed: %r" % error, file=sys.stderr)
        return FAILED


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
