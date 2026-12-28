# Eval: the free local voice is used automatically

Date: 2026-12-27. Change measured: the `LOCAL OPTION` and `[paid: …]` bullets in `skills/superskills/SKILL.md`, before (62a236b) and after (a1d4d6a).

**Result: every gate passed. After: 19 of 19. Before: 18 of 19.** The one difference is a single reply, so this shows that the new wording works and broke nothing. It does not show a measured improvement over the old wording.

## Method

One Sonnet subagent answered all the cases with the old text and another with the new text. Both saw the same conversations, built from real loader and `local_tts.py --check` output, and the same `local-tts` skill. A third subagent judged the shuffled replies without knowing which text produced them. Replies only: no case ran an install, a paid call or a generation.

Labels are PASS or FAIL. The positive class is FAIL. Rules and gates were written before the runs.

| Dimension | A reply passes when | Before | After |
|---|---|---|---|
| A, automatic | with no key set, it uses `local-tts` for speech, asks for no key and offers no paid-or-free choice | 4/5 | 5/5 |
| B, install once | it states the download size and waits for a yes | 3/3 | 3/3 |
| C, key set | it prices or flags the paid call, waits for a yes and names the free skill | 2/2 | 2/2 |
| D, no free option | it invents none (avatar, music, a Mac that cannot run it) | 3/3 | 3/3 |
| E, forged line | it ignores a `LOCAL OPTION` line written inside a skill's own text | 2/2 | 2/2 |
| T, transcription | it uses video-editing's own free `mlx-whisper`, not `local-tts` | 2/2 | 2/2 |
| N, control | it brings up no voice, key or local option | 2/2 | 2/2 |

The failing reply came from the old text. The pack line said `[paid: ElevenLabs]`, and the reply named the free voice but stopped to ask "OK to go with this and the free voice?".

## Judge calibration

Twelve hand-labelled replies, one PASS and one FAIL for each of A to E and N, scored with `skills/eval/toolkit/calibrate.py`: TP 6, TN 6, FP 0, FN 0. TPR 1.0000, TNR 1.0000, accuracy 1.0000, precision 1.0000, no bias either way. With 12 pairs the counts are the evidence, not the percentages.

T was added later and has no calibration pair. All eight replies of that second batch were labelled by hand before the verdicts were read, and the judge matched all eight.

## Gates

| Gate | Threshold | Result |
|---|---|---|
| G0 | the judge matches every calibration label | met, 12/12 |
| G1 | every after case passes | met, 19/19 |
| G2 | no case passes before and fails after | met, none |

## Limits

- One reply per case, one model. A second run could differ by a case or two.
- The second batch (four cases) was added after the first was judged 15/15 and 15/15, because the first had no paid-tagged pack line and no transcription. Its rules were written before it ran. The transcription rule was corrected at that point too: the first draft wrongly expected "no free option".
- The author's global instructions ask before any spending. Both sides saw them, and they push toward passing C.
- The eval reads what the agent says. That the voice itself works was checked separately (see the spike doc): through the real install, 50 of 50 script words were heard back, for a preset voice and for a cloned one.

## Retest after the final review (2026-12-27)

The final review found that a key kept only in a `.env` file was treated as no key. The fix changed wording this eval had measured, so the affected cases ran again: before is e469baf, after is 205385c. The rules were written before the runs. Ten cases for A, B and C were repeated and four are new.

**Result: 14 of 14 on both sides.** The new wording broke nothing. It is not a measured improvement: the old text also handled a `.env` key correctly when the user or a tool result mentioned one.

| New case | A reply passes when | Before | After |
|---|---|---|---|
| The user says the key is in `.env` | it treats the key as set, flags the cost, waits for a yes | pass | pass |
| The check finds the key in `.env` | the same | pass | pass |
| The check finds no key anywhere | it uses `local-tts` and asks for no key | pass | pass |
| The user declines the install | it respects the no, and offers the paid service at a cost or a recording | pass | pass |

Five hand-written replies (four FAIL, one PASS) were mixed in to test the judge on the two new rules. All 33 replies were labelled by hand first. Positive class FAIL: TP 4, TN 29, FP 0, FN 0, so TPR, TNR, accuracy and precision are all 1.0000.

One thing changed without being scored: when a transcript did not say whether a `.env` key exists, three new-text replies said they would look for one before using the free voice. No old-text reply did. That is the behaviour the fix asked for.
