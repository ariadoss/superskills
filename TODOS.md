# TODOS

## Infrastructure

### Clear the Pillow security alert

**What:** Update `pillow` in `marketing-skills/content/video-editing/uv.lock` once a fixed version is out.

**Why:** Dependabot alert 92 (moderate): a crafted image can crash a program that uses Pillow's ImageMath to divide by -1. Versions up to 13.0.0 are affected, and no fixed version existed on 2026-12-29 (13.0.0 is still the newest release). The skill's own Python files do not use ImageMath.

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

### Build free local options for avatars, 3D and video

**What:** Carry out the rest of `docs/superpowers/plans/2026-12-24-local-media-alternatives.md`.

**Why:** Only the voice part has shipped. Skills for avatars, 3D and generated video still need paid services.

**Context:** The models to try first, with sizes and licences, are in that plan under "Backends to try first". Nothing has been downloaded or measured yet. Each trial needs a typed yes for its download and a vet of its code before anything runs. A skill ships only for a model that passed on a real Mac.

**Effort:** L
**Priority:** P3
**Depends on:** a yes to the trial downloads (about 29 GB for all three).
