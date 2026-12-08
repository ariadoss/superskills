# D-B results: design-system-extract stops at baseline ceiling (run 2026-12-07)

Protocol and gate: `2026-12-07-db-x-PREREG.md` (kit commit 8104f65, before any run). Nothing was changed after the runs.

## Decision

**Closed at baseline ceiling. The candidate step-4 wording was not run and is not adopted.** The current skill text recovered every keyed token and every keyed component state on all six fixtures in all 18 runs, so no fixture leaves headroom and the gate ("beat the current skill text on >= 4/6 fixtures with no fixture worse") cannot be reached. A ceiling stop means no headroom in these cases, not that the candidate wording has no effect.

## Numbers

| Stage | Runs | ok | Token recall | Token precision | Non-tokens written | States |
|---|---|---|---|---|---|---|
| Pilot (parcelpoint) + baseline (other 5) | 18 | 18 | 615/615 | 615/615 | 0 | 204/204 |

- Every fixture's mean is 1.0 on both metrics, with a same-arm spread of 0 on every fixture. Headroom fixtures: none, so `baseline_ceiling.stop` and the alternative reading's stop are both true.
- Pooled Wilson lower bounds: tokens 0.994, states 0.982.
- Status counts: 0 missing, 0 invalid, 0 not fired, 0 excluded. Each run reported reading only its own `index.html`, `index-2.html` and `styles.css`. A grep of the 36 built prompts found no key, `keys.json` or `specs.py` path.
- Ungated: 12.2 colors emitted per run on average, and 246 unkeyed states credited across runs (states the agent listed that the key does not hold; they cost nothing under the rubric).
- About 56k subagent tokens per run, about 1.0M in all. The 18 candidate runs were not spent.

## Why the ceiling, and what a follow-on needs

The fixtures were revised before any run so that a naive copy no longer scores 100% (compiled CSS, no custom properties, mixed equivalent value forms, 8 near-duplicate decoys per fixture; the naive "every distinct value" list scores token F1 0.895). The model still separated every decoy from every token. One likely reason: each stylesheet keeps a `/* utilities */` block (`.gap-0` to `.gap-5` and similar) that spells out the named scale, and the pilot output cites it ("The `/* utilities */` block in styles.css defines the named scale"). A follow-on that wants headroom should drop the utility block, take tokens only from component rules, and add real-site noise (vendor resets, third-party widget CSS), or extract from rendered pages with no stylesheet access.
