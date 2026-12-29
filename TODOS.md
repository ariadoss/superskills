# TODOS

## Infrastructure

### Speed up tests/export-humanize.bats

**What:** Share one export across the read-only tests in `tests/export-humanize.bats` instead of re-running `scripts/export-humanize.sh` in each.

**Why:** Once `tests/run.sh` runs files in parallel, the suite takes as long as its slowest file. This one alone took 869 s of an 893 s parallel run (the serial total is 2,354 s).

**Context:** Measured 2026-12-21 during the eng review of `docs/superpowers/plans/2026-12-21-repo-hygiene-and-test-speed.md` (ledger R15). The file has 19 tests, and at least 7 of them call the export, which does not finish until the exported tree's own bats suite passes, so each of those runs the humanize toolkit suite again. Start with `grep -n 'export-humanize.sh' tests/export-humanize.bats` and time a single export. Move the read-only checks onto one export made in `setup_file`. Tests that change a fake tree keep their own copies.

**Effort:** S
**Priority:** P3
**Depends on:** the parallel runner (Task 1 of that plan) landing first, so the gain can be measured.

### Speed up the humanize scan on very long lines

**What:** Make `skills/humanize/toolkit/userfacing.py extract` faster on one very long line of code, such as a minified JavaScript file.

**Why:** The test "a single very long line of strings cannot stall the scanner" in `tests/humanize-toolkit.bats` has a 20-second limit. On a busy machine the scan took 7 to 15 seconds, and heavier load can push it past the limit. `tests/export-humanize.bats` reruns that whole test file many times, so it fails now and then.

**Context:** Seen 2026-12-28 while releasing 2.62.0. A different export test failed from run to run, and one failing test passed once the limit was tripled. Profile the scan on the test's own input (30,000 repeats of `var a="x y";` on one line). Fix the scan and keep the limit as it is.

**Effort:** S
**Priority:** P2
**Depends on:** nothing. Sharing one export (above) makes the failure rarer but does not fix it.

### Clear the Pillow security alert

**What:** Update `pillow` in `marketing-skills/content/video-editing/uv.lock` once a fixed version is out.

**Why:** Dependabot alert 92 (moderate): a crafted image can crash a program that uses Pillow's ImageMath to divide by -1. Versions up to 13.0.0 are affected, and no fixed version existed on 2026-12-28.

**Effort:** S
**Priority:** P3
**Depends on:** a fixed Pillow release.

## Local voice (`local-tts`)

### Listen to the voices and test cloning on a real person

**What:** Listen to a preset take and a cloned take, then clone a real voice with that person's consent and judge how close it sounds.

**Why:** The 2.62.0 checks covered files, timings and transcripts. Nobody has judged the sound, and cloning was only tried on a synthetic voice.

**Effort:** S
**Priority:** P2
**Depends on:** a person to listen, and a consenting speaker.

### Re-run the eval on the ElevenLabs key check

**What:** Repeat the `local-tts` before and after eval with the current key check.

**Why:** Commit `cfac270` changed how the check finds a key in `.env` after the last eval round. It was tested and reviewed, but not re-evaluated.

**Context:** The method, cases and earlier results are in `docs/superpowers/plans/2026-12-24-local-media-eval.md`.

**Effort:** S
**Priority:** P3
**Depends on:** nothing.

### Handle the remaining path edge cases

**What:** Fix these gaps in `local-tts` and the skills that call it:

- A calling-skill folder written as `~/...` reads as "no key", so the free voice is used even when a key is set.
- `--words` can point inside the folder named by `--out`.
- An output folder that is a dangling symlink is not handled cleanly.
- Two new output names that differ only in Unicode form (NFC or NFD) are not seen as the same file.
- The `superskills` skill mentions `.env` keys in its text only and has no check for them.
- The video-editing `install.md` checks `~/Developer/video-use/.env`, whatever the real install folder is.

**Why:** Found in the final review of 2.62.0. None of them overwrites a source file.

**Effort:** S
**Priority:** P3
**Depends on:** nothing.

### Build free local options for avatars, 3D and video

**What:** Carry out the rest of `docs/superpowers/plans/2026-12-24-local-media-alternatives.md`.

**Why:** Only the voice part has shipped. Skills for avatars, 3D and generated video still need paid services.

**Context:** The models are several gigabytes each, so every install must ask first.

**Effort:** L
**Priority:** P3
**Depends on:** choosing which one to build first.
