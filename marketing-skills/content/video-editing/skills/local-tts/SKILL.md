---
name: local-tts
description: "Make a voiceover on this Mac with a local Qwen3-TTS model: free, no API key, English, with word timings. Use when a task or another skill needs text to speech and ELEVENLABS_API_KEY is not set, or when the user asks for a free, offline or local voiceover. Not for transcription, music, sound effects or voice conversion."
metadata:
  upstream: https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-0.6B-CustomVoice-8bit
  upstream_clone: https://huggingface.co/mlx-community/Qwen3-TTS-12Hz-1.7B-Base-bf16
  model_license: Apache-2.0
  timing_model: https://huggingface.co/ggerganov/whisper.cpp
  timing_model_license: MIT
---

# Local voiceover

Speech made on this Mac by a Qwen3-TTS model. Nothing is sent anywhere and nothing is billed.

## When it applies

- The paid voice service's key (named in the description) is not set: use this straight away. Do not ask for a key.
- The key is set: the paid service stays available. Say this one is free. Price the paid call and wait for a typed yes before making it.
- The user asked for free or local: use this, whatever the key.

"Not set" means not in the environment and not in a `.env` the calling skill reads (for video-editing: its own folder's `.env` and `./.env`).

`<key-name>` is the key the description names. `<calling-skill-dir>` is the folder of the skill that sent you here; leave it unfilled if none did. This prints only where the key was found, never its value; no output means not set:

```bash
K="<key-name>"
D="<calling-skill-dir>"; case "$D" in "~/"*) D="$HOME/${D#??}" ;; esac
L=$(python3 -Ic 'import os,sys; f=sys.argv[1]; os.path.islink(f) and print(os.path.dirname(os.path.realpath(f))+"/.env")' "$D/SKILL.md")
grep -lsE "^[[:space:]]*${K}[[:space:]]*=[[:space:]]*[\"']*[^\"'[:space:]]" "$D/.env" "$L" ./.env
[ -n "$(printenv "$K")" ] && echo "set in the environment" || true
```

`<skill-dir>` below is the directory this SKILL.md was loaded from. Run the tool as `python3 -I <skill-dir>/tools/local_tts.py`.

## 1. Check

```bash
python3 -I <skill-dir>/tools/local_tts.py --check
```

Add `--clone` only for a cloned voice.

- **0**: go to step 2.
- **3**: not installed. Tell the user once what will be downloaded and the size it prints (about 3 GB for preset voices, 4.5 GB more for cloning), that it lands in `~/.superskills/local-media` and costs nothing to run. Wait for an explicit yes, then run the same command with `--install` in place of `--check`. Never install without that yes. A yes covers that set only. If they say no, offer the paid service at its price or a voice the user records, and do not ask again.
- **5**: this machine cannot run it. Say so, and offer the paid service at its price or a voice the user records. Do not suggest another tool you have not checked.
- **1**: report the printed error.

If `--install` stops with a `brew install` line, show it to the user. Run it only with their yes, then `--install` again.

## 2. Generate

Write the script to a file with your file tool. Never put the script text in a shell command.

```bash
python3 -I <skill-dir>/tools/local_tts.py --text-file script.txt --out voice.mp3 --words words.json --voice ryan
```

Preset voices: `serena`, `vivian`, `uncle_fu`, `ryan`, `aiden`, `ono_anna`, `sohee`, `eric`, `dylan`.
The default is `ryan`.

This writes the mp3, `words.json` and `words.reply.json`. The three must be different files.

### Cloning a voice

Only a voice the user owns or has permission to use. Ask if it is not plainly theirs. The recording should be 5 to 15 seconds and clean.

```bash
python3 -I <skill-dir>/tools/local_tts.py --text-file script.txt --out voice.mp3 --words words.json --ref-audio me.wav --ref-text me.txt
```

`--ref-text` is a file with exactly what the recording says. Leave `--voice` out.

## 3. Check the result

The tool prints how many words were heard. Exit 1 with a low count is a bad take: run it again once, then report. Listening is the user's call. Never claim it sounds good.

## In place of a paid voice step in another skill

Do that skill's voice step with this tool and continue at its next step.

- `words.json` is `[[word, start, end], ...]`, in seconds.
- `words.reply.json` has the same `alignment` shape the paid service returns, so a helper that reads that reply file reads this one (for example `vo-words.py --from-response`).
- Skip that skill's key check, upload and voice-id steps.
- Voice ids, stability and style settings have no equivalent. Drop them and say so.

## Limits

- Only English has been tested.
- Speech only.
- Apple Silicon only.
- Roughly real time or faster on an M3 Max.
- Output varies between takes.
