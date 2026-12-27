# Local media spike: text to speech

Measured 2026-12-27 on an M3 Max (64 GB), offline (`HF_HUB_OFFLINE=1`), `mlx-audio` 0.6.13, Python 3.12. The input is the 52-word script in `tests/fixtures/local-tts/script.txt`. "Word errors" compares the script with a `whisper-cli` (small.en) transcript of the audio. One or two runs each, so read these as indications.

| Candidate | License | Download | Wall time | Audio | Peak memory | Word errors | Result |
|---|---|---|---|---|---|---|---|
| Qwen3-TTS 0.6B CustomVoice 8-bit, voice `Ryan` | Apache-2.0 | 1.97 GB | 12.0 to 13.5 s | 19 to 22 s | 2.4 GB | 0, 0 and 1 of 52 (an audible sigh) | pass |
| Qwen3-TTS 1.7B Base bf16, cloned voice | Apache-2.0 | 4.54 GB | 12.5 s | 17.6 s | 4.7 GB | 0 of 52 | pass |
| Kokoro 82M bf16, voice `af_heart` | Apache-2.0 | 0.39 GB | none | none | none | none | fail |

- **Kokoro** needs `misaki[en]`, which brings spaCy and PyTorch (venv 1.2 GB against 481 MB without). It tries to download a spaCy language package at run time, and with that package supplied it stops on `module 'torch.jit' has no attribute 'script'` (torch 2.16.0). An older torch pin was not tried: Qwen passed with the smaller venv.
- **Run-time downloads:** none for Qwen. `pip freeze` is identical before and after, with Hugging Face offline.
- **Cloning** was tested against a synthetic reference, so this measures speed and wording, not likeness.
- `--ref_audio` without `--ref_text` makes mlx-audio fetch another whisper model. The tool must require the transcript.
- **Not measured:** forced alignment (needs a further model download), languages other than English, how the voices sound to a listener, and every 3D, avatar and video candidate (those downloads are not approved).
- Pinned revisions and file hashes: `marketing-skills/content/video-editing/skills/local-tts/tools/pins.json`.
